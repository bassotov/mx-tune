import Foundation
import IOKit.hid

enum HIDPPError: Error, CustomStringConvertible {
    case io(IOReturn)
    case timeout
    case device(UInt8)
    case unsupported(UInt16)

    var description: String {
        switch self {
        case .io(let s): return String(format: "IOKit error 0x%08x", s)
        case .timeout: return "no reply from the mouse"
        case .device(let c): return "mouse returned HID++ error \(c)"
        case .unsupported(let f): return String(format: "feature 0x%04x not supported", f)
        }
    }
}

/// Run-loop mode used while waiting for a reply. Input reports are delivered in it,
/// but blocks queued by the UI are not, so requests never interleave.
let hidWaitMode = CFRunLoopMode("MXTuneHIDWait" as CFString)

/// A HID++ 2.0 device reached directly over Bluetooth (device index 0xFF).
/// Every method must be called on the HID thread that owns the device's run loop.
final class HIDPPDevice {
    let device: IOHIDDevice
    let name: String

    /// Called for unsolicited reports: (feature index, function, params).
    var onNotification: ((UInt8, UInt8, [UInt8]) -> Void)?

    private let softwareID: UInt8 = 0x0A
    private var featureIndex: [UInt16: UInt8] = [:]
    private var pending: (feature: UInt8, function: UInt8)?
    private var reply: [UInt8]?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)

    init(device: IOHIDDevice) {
        self.device = device
        name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? "Logitech mouse"
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, _, _, _, _, report, length in
            let me = Unmanaged<HIDPPDevice>.fromOpaque(context!).takeUnretainedValue()
            me.handle(Array(UnsafeBufferPointer(start: report, count: length)))
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    func close() {
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
    }

    deinit { buffer.deallocate() }

    private func handle(_ r: [UInt8]) {
        guard r.count >= 5, r[0] == 0x11 else { return }
        if let p = pending {
            if r[2] == p.feature, r[3] >> 4 == p.function, r[3] & 0x0F == softwareID { reply = r; return }
            if r[2] == 0xFF, r[3] == p.feature, r[4] & 0x0F == softwareID { reply = r; return }
        }
        if r[3] & 0x0F == 0 { onNotification?(r[2], r[3] >> 4, Array(r[4...])) }
    }

    /// Sends one long HID++ request and waits for its reply. Returns the 16 parameter bytes.
    @discardableResult
    func request(_ feature: UInt8, _ function: UInt8, _ params: [UInt8] = [], timeout: TimeInterval = 1) throws -> [UInt8] {
        var msg: [UInt8] = [0x11, 0xFF, feature, (function << 4) | softwareID] + params
        msg += [UInt8](repeating: 0, count: max(0, 20 - msg.count))
        pending = (feature, function)
        reply = nil
        defer { pending = nil }
        let status = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0x11, msg, msg.count)
        guard status == kIOReturnSuccess else { throw HIDPPError.io(status) }
        let deadline = Date().addingTimeInterval(timeout)
        while reply == nil, Date() < deadline {
            CFRunLoopRunInMode(hidWaitMode, 0.01, true)
        }
        guard let r = reply else { throw HIDPPError.timeout }
        if r[2] == 0xFF { throw HIDPPError.device(r[5]) }
        return Array(r[4...])
    }

    /// Index of a feature on this device, or nil if the device lacks it.
    func index(of feature: UInt16) throws -> UInt8? {
        if let i = featureIndex[feature] { return i == 0 ? nil : i }
        let r = try request(0x00, 0, [UInt8(feature >> 8), UInt8(feature & 0xFF)])
        featureIndex[feature] = r[0]
        return r[0] == 0 ? nil : r[0]
    }

    func require(_ feature: UInt16) throws -> UInt8 {
        guard let i = try index(of: feature) else { throw HIDPPError.unsupported(feature) }
        return i
    }
}

// MARK: - Features used by MX Tune

enum Feature {
    static let wirelessStatus: UInt16 = 0x1D4B
    static let battery: UInt16 = 0x1004
    static let reprogControls: UInt16 = 0x1B04
    static let smartShift: UInt16 = 0x2111
    static let hiresWheel: UInt16 = 0x2121
    static let adjustableDPI: UInt16 = 0x2201
    static let haptics: UInt16 = 0x19B0
}

struct DPIInfo: Equatable { var current: Int; var min: Int; var max: Int; var step: Int }
struct WheelState: Equatable { var mode: UInt8; var threshold: Int; var force: Int }
struct HapticState: Equatable { var enabled: Bool; var level: Int }

extension HIDPPDevice {
    func dpi() throws -> DPIInfo {
        let f = try require(Feature.adjustableDPI)
        let list = try request(f, 1, [0])
        // List format: sensor byte, then 16-bit values; a value >= 0xE000 is a step between neighbours.
        var values: [Int] = []
        var step = 50
        var i = 1
        while i + 1 < list.count {
            let v = Int(list[i]) << 8 | Int(list[i + 1])
            if v == 0 { break }
            if v >= 0xE000 { step = v & 0x1FFF } else { values.append(v) }
            i += 2
        }
        let now = try request(f, 2, [0])
        return DPIInfo(current: Int(now[1]) << 8 | Int(now[2]),
                       min: values.min() ?? 200, max: values.max() ?? 8000, step: step)
    }

    func setDPI(_ dpi: Int) throws {
        let f = try require(Feature.adjustableDPI)
        try request(f, 3, [0, UInt8(dpi >> 8), UInt8(dpi & 0xFF)])
    }

    func wheel() throws -> WheelState {
        let f = try require(Feature.smartShift)
        let r = try request(f, 1)
        return WheelState(mode: r[0], threshold: Int(r[1]), force: Int(r[2]))
    }

    /// mode: 0 = keep, 1 = free spin, 2 = ratchet. threshold 0xFF = never auto-disengage.
    func setWheel(mode: UInt8, threshold: Int, force: Int) throws {
        let f = try require(Feature.smartShift)
        try request(f, 2, [mode, UInt8(clamping: threshold), UInt8(clamping: force)])
    }

    /// The wheel's mode byte (hi-res wheel feature): bit 0 sends wheel movement to HID++ instead of
    /// the HID mouse report, bit 1 is high resolution, bit 2 inverts. nil if the mouse lacks it.
    func wheelMode() throws -> UInt8? {
        guard let f = try index(of: Feature.hiresWheel) else { return nil }
        return try request(f, 1)[0]
    }

    func setWheelMode(_ mode: UInt8) throws {
        guard let f = try index(of: Feature.hiresWheel) else { return }
        try request(f, 2, [mode])
    }

    func batteryPercent() throws -> Int? {
        guard let f = try index(of: Feature.battery) else { return nil }
        return Int(try request(f, 1)[0])
    }

    /// Control IDs of every reprogrammable control the device can divert to software.
    func divertableControls() throws -> Set<UInt16> {
        let f = try require(Feature.reprogControls)
        let count = try request(f, 0)[0]
        var cids: Set<UInt16> = []
        for i in 0..<count {
            let r = try request(f, 1, [i])
            let flags = r[4]
            if flags & 0x20 != 0 { cids.insert(UInt16(r[0]) << 8 | UInt16(r[1])) }
        }
        return cids
    }

    /// nil if the mouse has no haptic motor (e.g. MX Master 3).
    func haptics() throws -> HapticState? {
        guard let f = try index(of: Feature.haptics) else { return nil }
        let r = try request(f, 1)
        return HapticState(enabled: r[0] & 1 == 1, level: Int(r[1]))
    }

    /// level 1...100
    func setHaptics(enabled: Bool, level: Int) throws {
        guard let f = try index(of: Feature.haptics) else { return }
        try request(f, 2, [enabled ? 1 : 0, UInt8(clamping: level)])
    }

    func playHaptic(_ waveform: UInt8 = 0) throws {
        guard let f = try index(of: Feature.haptics) else { return }
        try request(f, 4, [waveform])
    }

    /// Diverted controls stop doing their native thing and report presses to us instead.
    func setDiverted(_ cid: UInt16, _ divert: Bool) throws {
        let f = try require(Feature.reprogControls)
        try request(f, 3, [UInt8(cid >> 8), UInt8(cid & 0xFF), divert ? 0x03 : 0x02, 0, 0])
    }
}

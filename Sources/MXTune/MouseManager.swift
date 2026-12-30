import AppKit
import IOKit.hid
import os

let log = Logger(subsystem: "dev.pasha.mxtune", category: "mouse")

/// Owns the HID thread: finds the mouse, pushes settings to it, and turns diverted presses into actions.
/// `@Published` state lives on the main thread; everything prefixed "hid" runs on the HID thread.
final class MouseManager: ObservableObject {
    static let shared = MouseManager()

    @Published private(set) var deviceName: String?
    @Published private(set) var battery: Int?
    @Published private(set) var dpiInfo: DPIInfo?
    @Published private(set) var wheelState: WheelState?
    @Published private(set) var hapticState: HapticState?
    @Published private(set) var controls: [Control] = []
    /// The mouse can send its wheel to MX Tune (hi-res wheel feature), so "Scroll every notch" works.
    @Published private(set) var canScrollEveryNotch = false
    @Published private(set) var lastPressed: Control?
    @Published private(set) var error: String?
    /// Accessibility: needed to post shortcuts and clicks.
    @Published private(set) var trusted = AXIsProcessTrusted()
    /// Input Monitoring: needed to open the mouse at all.
    @Published private(set) var canReadMouse = MouseManager.inputMonitoringGranted()
    /// Who has the mouse when another copy of MX Tune holds it (the menu bar app or the droplet),
    /// else nil. Only one copy may talk to the mouse: two would read each other's replies and undo
    /// each other's remaps.
    @Published private(set) var heldElsewhere: String?
    @Published var config: Config {
        didSet {
            guard config != oldValue else { return }
            config.save()
            let c = config
            hid { self.hidConfig = c; self.hidApply() }
        }
    }

    private var runLoop: CFRunLoop?
    private var manager: IOHIDManager?
    private var trustTimer: Timer?
    private var workspaceObserver: NSObjectProtocol?
    private var hidRunning = false
    /// The open, exclusively locked ownership file while this copy owns the mouse.
    private var ownerFD: Int32 = -1

    // HID-thread state
    private var hidConfig: Config
    private var mouse: HIDPPDevice?
    private var available: [Control] = []
    private var reprogIndex: UInt8?
    private var wirelessIndex: UInt8?
    private var wheelIndex: UInt8?
    /// The wheel mode the mouse had before MX Tune took the wheel, given back when it lets go.
    private var nativeWheelMode: UInt8 = 0
    private var wheelTaken = false
    private var held = HeldButtons()

    private let frontmostLock = NSLock()
    private var _frontmost: String?
    private var frontmost: String? {
        get { frontmostLock.lock(); defer { frontmostLock.unlock() }; return _frontmost }
        set { frontmostLock.lock(); _frontmost = newValue; frontmostLock.unlock() }
    }

    private init() {
        let c = Config.load()
        config = c
        hidConfig = c
        if !FileManager.default.fileExists(atPath: Config.fileURL.path) { c.save() }
    }

    // MARK: Lifecycle (main thread)

    func start() {
        RingHaptics.shared.tick = { [weak self] in
            guard let self, self.config.ringTicks ?? true, self.config.haptics?.enabled ?? self.hapticState?.enabled ?? false else { return }
            self.hid { try? self.mouse?.playHaptic(Self.tickWaveform) }
        }
        guard runLoop == nil else { return }
        frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            self?.frontmost = app?.bundleIdentifier
        }

        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [self] in
            let rl = CFRunLoopGetCurrent()!
            runLoop = rl
            CFRunLoopAddCommonMode(rl, hidWaitMode)
            hidRunning = true
            held.startListening()
            hidSetUpManager(rl)
            ready.signal()
            while hidRunning { CFRunLoopRunInMode(.defaultMode, 3600, false) }
        }
        thread.name = "MXTune.HID"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()

        watchTrust()
    }

    /// Hands every control back to the mouse so it still works after MX Tune quits.
    func shutdown() {
        let done = DispatchSemaphore(value: 0)
        hid { [self] in
            // Release first: the app in front shouldn't wait for the mouse to answer.
            for a in held.stopListening() { Synth.perform(a, down: false) }
            if let m = mouse {
                for c in available { try? m.setDiverted(c.cid, false) }
                if wheelTaken { try? m.setWheelMode(nativeWheelMode) }
            }
            wheelTaken = false
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
    }

    /// Full teardown, for hosts that turn MX Tune off without quitting (Droppy's deactivate):
    /// hands the buttons back, closes the mouse, ends the HID thread and every observer.
    func stop() {
        guard let rl = runLoop else { return }
        shutdown()
        let done = DispatchSemaphore(value: 0)
        hid { [self] in
            mouse?.close()
            mouse = nil
            if let m = manager {
                IOHIDManagerUnscheduleFromRunLoop(m, rl, CFRunLoopMode.commonModes.rawValue)
                IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
            }
            manager = nil
            managerOpen = false
            releaseOwnership()
            hidRunning = false
            CFRunLoopStop(rl)
            done.signal()
        }
        _ = done.wait(timeout: .now() + 2)
        runLoop = nil
        if let o = workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        workspaceObserver = nil
        trustTimer?.invalidate()
        trustTimer = nil
        RingHaptics.shared.stop()
        deviceName = nil
        battery = nil
        heldElsewhere = nil
    }

    /// Picks up hand edits to config.json (e.g. per-app overrides).
    func reloadConfigFromDisk() {
        let disk = Config.load()
        if disk != config { config = disk }
    }

    static func inputMonitoringGranted() -> Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }

    /// Polls both permissions until granted; opens the mouse the moment Input Monitoring lands.
    private func watchTrust() {
        trustTimer?.invalidate()
        guard !(trusted && canReadMouse) else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self else { return t.invalidate() }
            if !self.trusted, AXIsProcessTrusted() {
                self.trusted = true
                self.hid { self.hidApply() } // Scroll every notch waits for this grant
            }
            if !self.canReadMouse, Self.inputMonitoringGranted() {
                self.canReadMouse = true
                self.hid { self.hidOpenManager() }
            }
            if self.trusted && self.canReadMouse { t.invalidate() }
        }
    }

    // MARK: One owner

    private static var ownerURL: URL {
        Config.fileURL.deletingLastPathComponent().appendingPathComponent("mouse.lock")
    }

    /// What this process is called in the other copy's message.
    private static var ownerName: String {
        Bundle.main.bundleIdentifier == "dev.pasha.mxtune" ? "the MX Tune menu bar app" : "the MX Tune droplet in Droppy"
    }

    private enum Ownership: Equatable {
        case ours, theirs
        /// The lock can't be used at all, so nobody knows whether another copy has the mouse.
        case unknown(String)
    }

    /// Takes the ownership lock without waiting. The kernel drops it when this process exits,
    /// crashes included, so a stale lock can't block the next copy. O_CLOEXEC keeps it out of child
    /// processes: one Droppy started would otherwise hold the mouse after Droppy itself quit.
    private func acquireOwnership() -> Ownership {
        if ownerFD >= 0 { return .ours }
        try? FileManager.default.createDirectory(at: Self.ownerURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = open(Self.ownerURL.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard fd >= 0 else { return .unknown(String(cString: strerror(errno))) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            let code = errno
            close(fd)
            return code == EWOULDBLOCK ? .theirs : .unknown(String(cString: strerror(code)))
        }
        ftruncate(fd, 0)
        let name = Array(Self.ownerName.utf8)
        _ = name.withUnsafeBufferPointer { pwrite(fd, $0.baseAddress, $0.count, 0) }
        ownerFD = fd
        return .ours
    }

    private func releaseOwnership() {
        guard ownerFD >= 0 else { return }
        flock(ownerFD, LOCK_UN)
        close(ownerFD)
        ownerFD = -1
    }

    private static func currentHolder() -> String {
        (try? String(contentsOf: ownerURL, encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 } ?? "another copy of MX Tune"
    }

    // MARK: Thread hops

    private func hid(_ block: @escaping () -> Void) {
        guard let rl = runLoop else { return }
        CFRunLoopPerformBlock(rl, CFRunLoopMode.defaultMode.rawValue, block)
        CFRunLoopWakeUp(rl)
    }

    private func hid(after seconds: Double, _ block: @escaping () -> Void) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { self.hid(block) }
    }

    private func main(_ block: @escaping () -> Void) {
        DispatchQueue.main.async(execute: block)
    }

    // MARK: HID thread

    private func hidSetUpManager(_ rl: CFRunLoop) {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        // Logitech's HID++ long-report collection.
        IOHIDManagerSetDeviceMatching(m, [
            kIOHIDVendorIDKey: 0x046D,
            kIOHIDDeviceUsagePageKey: 0xFF43,
            kIOHIDDeviceUsageKey: 0x0202,
        ] as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { ctx, _, _, device in
            let me = Unmanaged<MouseManager>.fromOpaque(ctx!).takeUnretainedValue()
            me.hid { me.hidAttach(device, attempt: 1) }
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { ctx, _, _, device in
            let me = Unmanaged<MouseManager>.fromOpaque(ctx!).takeUnretainedValue()
            me.hid { me.hidDetach(device) }
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(m, rl, CFRunLoopMode.commonModes.rawValue)
        manager = m
        if Self.inputMonitoringGranted() {
            hidOpenManager()
        } else {
            IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) // shows the system prompt once
        }
    }

    private var managerOpen = false

    private func hidOpenManager() {
        guard let m = manager, !managerOpen, hidRunning else { return }
        switch acquireOwnership() {
        case .ours:
            break
        case .theirs:
            let holder = Self.currentHolder()
            main { if self.heldElsewhere != holder { self.heldElsewhere = holder } }
            hid(after: 2) { self.hidOpenManager() } // takes over once the other copy quits
            return
        case .unknown(let reason):
            // Leave the mouse alone: two copies running unlocked would fire every press twice.
            let message = "Couldn't lock the mouse for this copy of MX Tune: \(reason)"
            main {
                guard self.error != message else { return }
                log.error("\(message, privacy: .public)")
                self.error = message
            }
            hid(after: 2) { self.hidOpenManager() }
            return
        }
        main {
            guard self.heldElsewhere != nil else { return }
            self.heldElsewhere = nil
            self.reloadConfigFromDisk() // the other copy may have changed it since this one launched
        }
        let status = IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
        guard status == kIOReturnSuccess else {
            log.error("IOHIDManagerOpen failed: \(status)")
            IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone))
            releaseOwnership() // this copy can't use the mouse, so let the other one have it
            return
        }
        managerOpen = true
        // Devices matched before the open never re-fire the matching callback.
        for device in (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? [] {
            hidAttach(device, attempt: 1)
        }
    }

    private func hidAttach(_ device: IOHIDDevice, attempt: Int) {
        guard managerOpen, mouse == nil else { return }
        let d = HIDPPDevice(device: device)
        do {
            // Only mice: keyboards share the HID++ collection but have no DPI feature.
            guard try d.index(of: Feature.adjustableDPI) != nil,
                  let reprog = try d.index(of: Feature.reprogControls) else { d.close(); return }
            reprogIndex = reprog
            wirelessIndex = try d.index(of: Feature.wirelessStatus)
            wheelIndex = try d.index(of: Feature.hiresWheel)
            wheelTaken = false
            // A crash can leave the wheel sent to HID++; the mouse's own mode never has bit 0 set.
            if let mode = try d.wheelMode() { nativeWheelMode = mode & ~0x01 }
            let cids = try d.divertableControls()
            available = Control.allCases.filter { cids.contains($0.cid) }
            d.onNotification = { [weak self] f, fn, p in self?.hidNotification(f, fn, p) }
            mouse = d
            let name = d.name, controls = available, wheel = wheelIndex != nil
            log.info("attached \(name, privacy: .public)")
            main { self.deviceName = name; self.controls = controls; self.canScrollEveryNotch = wheel }
            hidApply()
        } catch {
            d.close()
            log.error("attach attempt \(attempt) failed: \(String(describing: error), privacy: .public)")
            if attempt < 5 { hid(after: Double(attempt)) { self.hidAttach(device, attempt: attempt + 1) } }
        }
    }

    private func hidDetach(_ device: IOHIDDevice) {
        guard let m = mouse, CFEqual(m.device, device) else { return }
        for a in held.releaseAll() { Synth.perform(a, down: false) }
        m.close()
        mouse = nil
        wheelTaken = false
        log.info("detached")
        main { self.deviceName = nil; self.battery = nil }
    }

    /// Pushes the whole config to the mouse. DPI, wheel and diversion are volatile, so this
    /// runs on every connect and every wake.
    private func hidApply() {
        // Once the buttons are handed back, a late wake or config change must not take them again.
        guard held.isListening, let m = mouse else { return }
        let c = hidConfig
        do {
            if let dpi = c.dpi { try m.setDPI(dpi) }
            if let w = c.wheel {
                try m.setWheel(mode: 0, threshold: w.smartShift ? w.sensitivity : 0xFF, force: w.force)
            }
            if let h = c.haptics { try m.setHaptics(enabled: h.enabled, level: h.level) }
            for control in available { try m.setDiverted(control.cid, c.needsDivert(control)) }
            if wheelIndex != nil {
                // Without Accessibility macOS drops the scrolls MX Tune posts, so a taken wheel would
                // do nothing: leave it with macOS until the grant lands (watchTrust applies again).
                let take = c.notchLines != nil && AXIsProcessTrusted()
                // Taken: wheel movement goes to HID++, one count per notch (low resolution).
                try m.setWheelMode(take ? (nativeWheelMode & ~0x02) | 0x01 : nativeWheelMode)
                wheelTaken = take
            }
            let info = try m.dpi()
            let wheel = try m.wheel()
            let battery = try? m.batteryPercent()
            let haptic = try? m.haptics()
            main {
                self.dpiInfo = info; self.wheelState = wheel; self.hapticState = haptic ?? nil
                self.battery = battery; self.error = nil
            }
        } catch {
            log.error("apply failed: \(String(describing: error), privacy: .public)")
            main { self.error = "Couldn't update the mouse: \(error)" }
        }
    }

    private func hidNotification(_ feature: UInt8, _ function: UInt8, _ p: [UInt8]) {
        if feature == reprogIndex, function == 0 {
            // Diverted buttons: up to four control IDs currently held.
            var now: Set<UInt16> = []
            for i in stride(from: 0, to: 8, by: 2) {
                let cid = UInt16(p[i]) << 8 | UInt16(p[i + 1])
                if cid != 0 { now.insert(cid) }
            }
            let changes = held.report(now) { cid in
                guard let control = Control.from(cid: cid) else { return nil }
                let action = hidConfig.action(for: control, app: frontmost)
                return action == .native ? control.nativeEquivalent : action
            }
            for change in changes {
                switch change {
                case .down(let cid, let action):
                    Synth.perform(action, down: true)
                    main {
                        // Switched off since: don't start watching the pointer for a ring.
                        guard self.runLoop != nil else { return }
                        if let control = Control.from(cid: cid) { self.flash(control) }
                        RingHaptics.shared.pressed(action)
                    }
                case .up(_, let action):
                    Synth.perform(action, down: false)
                    main { RingHaptics.shared.released(action) }
                }
            }
        } else if feature == wheelIndex, function == 0, p.count >= 3 {
            // Wheel movement while MX Tune has the wheel: signed notches, positive away from you.
            guard let lines = hidConfig.notchLines else { return }
            let notches = Int32(Int16(bitPattern: UInt16(p[1]) << 8 | UInt16(p[2])))
            Synth.scroll(lines: notches * Int32(lines) * (Synth.naturalScrolling ? -1 : 1))
        } else if feature == wirelessIndex, function == 0 {
            // Mouse woke up / reconnected and forgot its settings.
            hid(after: 0.3) { self.hidApply() }
        }
    }

    /// Short, light waveform used for ring ticks.
    static let tickWaveform: UInt8 = 4

    /// One pulse at the current strength, so a slider change can be felt.
    func previewHaptic() {
        hid { try? self.mouse?.playHaptic() }
    }

    // MARK: Settings shared by every UI (main thread)

    /// The wheel settings in force: the saved ones, else what the mouse reports.
    var currentWheel: WheelSettings {
        if let w = config.wheel { return w }
        let threshold = wheelState?.threshold ?? 10
        return WheelSettings(smartShift: threshold < 0xFF,
                             sensitivity: threshold < 0xFF ? max(1, threshold) : 10,
                             force: wheelState?.force ?? 75)
    }

    func updateWheel(_ change: (inout WheelSettings) -> Void) {
        var w = currentWheel
        change(&w)
        config.wheel = w
    }

    /// The pointer speed in force: the saved one, else what the mouse reports.
    var currentDPI: Int? { config.dpi ?? dpiInfo?.current }

    /// Sets the pointer speed, snapped to what the mouse accepts. One write to the mouse.
    func setDPI(_ dpi: Int) {
        var value = dpi
        if let info = dpiInfo {
            let step = max(info.step, 1)
            value = min(max(value, info.min), info.max)
            value = info.min + Int((Double(value - info.min) / Double(step)).rounded()) * step
        }
        config.dpi = value
    }

    var currentHaptics: HapticSettings {
        if let h = config.haptics { return h }
        return HapticSettings(enabled: hapticState?.enabled ?? true, level: max(1, hapticState?.level ?? 45))
    }

    func updateHaptics(_ change: (inout HapticSettings) -> Void) {
        var h = currentHaptics
        change(&h)
        config.haptics = h
    }

    /// Sample state for previews and screenshots, with no mouse and no HID thread. Call it before
    /// anything else touches `shared`: it also switches `Config` to `Config.sample`, so the user's
    /// config file is neither shown nor written.
    static func loadPreview() -> MouseManager {
        Config.preview = .sample
        let m = shared
        m.loadPreviewState()
        return m
    }

    private func loadPreviewState() {
        config = .sample
        deviceName = "MX Master 4 SE"
        battery = 80
        dpiInfo = DPIInfo(current: 1600, min: 200, max: 8000, step: 50)
        wheelState = WheelState(mode: 2, threshold: 12, force: 65)
        hapticState = HapticState(enabled: true, level: 75)
        controls = Control.allCases
        canScrollEveryNotch = true
        trusted = true
        canReadMouse = true
    }

    // MARK: Main thread

    private func flash(_ control: Control) {
        lastPressed = control
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            if self?.lastPressed == control { self?.lastPressed = nil }
        }
    }
}

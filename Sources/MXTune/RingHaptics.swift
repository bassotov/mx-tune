import AppKit
import CoreGraphics

/// Ticks the mouse's haptic motor each time the pointer crosses into a new slice of
/// Droppy's Action Ring. Droppy exposes no selection API, so this mirrors its geometry:
/// N slices from `ring_outerActions`, the first centred at 12 o'clock, picked by the
/// direction the pointer has moved since the ring opened.
final class RingHaptics {
    static let shared = RingHaptics()

    /// Plays one tick. Set by MouseManager.
    var tick: () -> Void = {}

    private static let droppy = "iordv.Droppy" as CFString
    /// Movement (points) before any slice counts as selected.
    private let deadZone = 20.0
    /// A press shorter than this is a tap: the ring stays open until a click.
    private let tapThreshold = 0.35

    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var active = false
    private var openedAt = Date()
    private var dx = 0.0, dy = 0.0
    private var slices = 8
    private var slice: Int?
    private var timeout: DispatchWorkItem?

    // MARK: Called on the main thread by MouseManager

    func pressed(_ action: Action) {
        guard isRingTrigger(action) else { return }
        if active { end(); return } // second press closes the ring
        begin()
    }

    func released(_ action: Action) {
        guard active, isRingTrigger(action) else { return }
        // Hold-to-select: releasing picks the slice and closes the ring.
        if Date().timeIntervalSince(openedAt) > tapThreshold { end() }
    }

    /// Removes the event tap entirely (host teardown).
    func stop() {
        end()
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        tapSource = nil
    }

    // MARK: Session

    private func begin() {
        let actions = CFPreferencesCopyAppValue("ring_outerActions" as CFString, Self.droppy) as? [Any]
        slices = max(2, actions?.count ?? 8)
        dx = 0; dy = 0; slice = nil
        openedAt = Date()
        active = true
        installTapIfNeeded()
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        let t = DispatchWorkItem { [weak self] in self?.end() }
        timeout = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: t)
    }

    private func end() {
        active = false
        timeout?.cancel()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
    }

    private func moved(_ ddx: Double, _ ddy: Double) {
        dx += ddx
        dy += ddy
        let next: Int?
        if (dx * dx + dy * dy).squareRoot() < deadZone {
            next = nil
        } else {
            // Clockwise angle from 12 o'clock (screen y grows downward).
            var angle = atan2(dx, -dy)
            if angle < 0 { angle += 2 * .pi }
            let width = 2 * .pi / Double(slices)
            next = Int((angle + width / 2) / width) % slices
        }
        if next != slice {
            slice = next
            if next != nil { tick() }
        }
    }

    /// Droppy stores its trigger as {"keyCode": 0xFF00 + mouse button, ...} for mouse buttons.
    private func isRingTrigger(_ action: Action) -> Bool {
        guard case .mouseButton(let n) = action,
              !NSRunningApplication.runningApplications(withBundleIdentifier: Self.droppy as String).isEmpty,
              let data = CFPreferencesCopyAppValue("ringShortcut" as CFString, Self.droppy) as? Data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let key = json["keyCode"] as? Int else { return false }
        return key == 0xFF00 + n
    }

    // MARK: Event tap (listen-only, enabled only while the ring is open)

    private func installTapIfNeeded() {
        guard tap == nil else { return }
        let types: [CGEventType] = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                                    .leftMouseDown, .rightMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let me = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .tailAppendEventTap,
                                           options: .listenOnly, eventsOfInterest: mask,
                                           callback: { _, type, event, ctx in
            let rh = Unmanaged<RingHaptics>.fromOpaque(ctx!).takeUnretainedValue()
            rh.handle(type, event)
            return Unmanaged.passUnretained(event)
        }, userInfo: me) else {
            log.error("ring haptics: event tap unavailable")
            return
        }
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        tap = port
        tapSource = source
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if active, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .leftMouseDown, .rightMouseDown:
            if active { end() } // a click picks the slice in tap mode
        default:
            if active {
                moved(event.getDoubleValueField(.mouseEventDeltaX), event.getDoubleValueField(.mouseEventDeltaY))
            }
        }
    }
}

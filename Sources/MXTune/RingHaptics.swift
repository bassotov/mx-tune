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

    /// Pointer monitors, installed only while the ring is open. The global one sees events bound
    /// for other apps; the local one sees those bound for this process, which is Droppy's own
    /// ring panel when MX Tune runs as a droplet.
    private var monitors: [Any] = []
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

    /// Stops listening entirely (host teardown).
    func stop() {
        end()
    }

    // MARK: Session

    private func begin() {
        let actions = CFPreferencesCopyAppValue("ring_outerActions" as CFString, Self.droppy) as? [Any]
        slices = max(2, actions?.count ?? 8)
        dx = 0; dy = 0; slice = nil
        openedAt = Date()
        active = true
        installMonitors()
        let t = DispatchWorkItem { [weak self] in self?.end() }
        timeout = t
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: t)
    }

    private func end() {
        active = false
        timeout?.cancel()
        removeMonitors()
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

    // MARK: Pointer monitors (listen-only, only while the ring is open)

    private static let watched: NSEvent.EventTypeMask = [
        .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged, .leftMouseDown, .rightMouseDown,
    ]

    private func installMonitors() {
        guard monitors.isEmpty else { return }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: Self.watched, handler: { [weak self] event in
            self?.handle(event)
        }) {
            monitors.append(global)
        } else {
            log.error("ring haptics: pointer monitor unavailable (Accessibility)")
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: Self.watched, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) {
            monitors.append(local)
        }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func handle(_ event: NSEvent) {
        guard active else { return }
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            end() // a click picks the slice in tap mode
        default:
            moved(Double(event.deltaX), Double(event.deltaY))
        }
    }
}

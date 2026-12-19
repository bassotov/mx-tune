import AppKit
import CoreGraphics

/// Turns actions into synthetic input. Needs Accessibility permission; without it macOS drops the events.
enum Synth {
    private static let source = CGEventSource(stateID: .hidSystemState)

    static func perform(_ action: Action, down: Bool) {
        switch action {
        case .native, .nothing:
            break
        case .mouseButton(let n):
            mouse(n, down: down)
        case .shortcut(let s):
            key(s.keyCode, flags: CGEventFlags(rawValue: s.modifiers), down: down)
        case .missionControl:
            if down { dock("com.apple.expose.awake") }
        case .appExpose:
            if down { dock("com.apple.expose.front.awake") }
        case .showDesktop:
            if down { dock("com.apple.showdesktop.awake") }
        case .spaceLeft:
            key(123, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad], down: down)
        case .spaceRight:
            key(124, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad], down: down)
        }
    }

    private static func mouse(_ n: Int, down: Bool) {
        let location = CGEvent(source: nil)?.location ?? .zero
        guard let e = CGEvent(mouseEventSource: source,
                              mouseType: down ? .otherMouseDown : .otherMouseUp,
                              mouseCursorPosition: location,
                              mouseButton: CGMouseButton(rawValue: UInt32(n)) ?? .center) else { return }
        e.setIntegerValueField(.mouseEventButtonNumber, value: Int64(n))
        e.post(tap: .cghidEventTap)
    }

    private static func key(_ code: UInt16, flags: CGEventFlags, down: Bool) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { return }
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }

    private typealias DockFn = @convention(c) (CFString, Int32) -> Void
    private static let coreDock: DockFn? = {
        let h = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY)
        guard let sym = dlsym(h, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(sym, to: DockFn.self)
    }()

    private static func dock(_ name: String) {
        coreDock?(name as CFString, 0)
    }
}

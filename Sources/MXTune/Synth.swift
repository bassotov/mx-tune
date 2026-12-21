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
            if down { openMissionControl() }
        case .appExpose:
            systemShortcut(SystemShortcut.appWindows, down: down)
        case .showDesktop:
            systemShortcut(SystemShortcut.showDesktop, down: down)
        case .spaceLeft:
            key(123, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad], down: down)
        case .spaceRight:
            key(124, flags: [.maskControl, .maskSecondaryFn, .maskNumericPad], down: down)
        }
    }

    /// Scrolls by whole lines, the way a notched wheel does. Positive moves the content down
    /// (scrolls up), before any natural-scrolling flip, which the caller applies.
    static func scroll(lines: Int32) {
        guard lines != 0 else { return }
        CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1, wheel1: lines, wheel2: 0, wheel3: 0)?
            .post(tap: .cghidEventTap)
    }

    /// macOS's "Natural scrolling" setting, which it applies to the wheel before apps see it.
    /// Events MX Tune posts skip that step, so it flips them itself.
    static var naturalScrolling: Bool {
        CFPreferencesCopyAppValue("com.apple.swipescrolldirection" as CFString, kCFPreferencesAnyApplication) as? Bool ?? true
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

    // MARK: Mission Control, App Exposé and Show Desktop, through public routes only

    private static func openMissionControl() {
        let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// One of macOS's own keyboard shortcuts (System Settings → Keyboard → Keyboard Shortcuts →
    /// Mission Control), read from where macOS keeps them so a customised one still works.
    struct SystemShortcut {
        /// The id macOS files it under in `com.apple.symbolichotkeys`.
        let id: String
        /// What macOS uses when the user never changed it.
        let fallbackKey: UInt16
        let fallbackFlags: UInt64

        /// "Application windows": ⌃↓.
        static let appWindows = SystemShortcut(id: "33", fallbackKey: 125, fallbackFlags: 0x84_0000 | 0x20_0000)
        /// "Show Desktop": F11.
        static let showDesktop = SystemShortcut(id: "36", fallbackKey: 103, fallbackFlags: 0x80_0000)

        /// The key and modifiers to press, or nil when the user switched the shortcut off.
        var resolved: (key: UInt16, flags: CGEventFlags)? {
            let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
            guard let entry = (all as? [String: Any])?[id] as? [String: Any] else {
                return (fallbackKey, CGEventFlags(rawValue: fallbackFlags))
            }
            if let enabled = entry["enabled"] as? Bool, !enabled { return nil }
            guard let value = entry["value"] as? [String: Any],
                  let parameters = value["parameters"] as? [Int], parameters.count == 3 else {
                return (fallbackKey, CGEventFlags(rawValue: fallbackFlags))
            }
            // [character, virtual key code, modifier flags]; the flags share CGEventFlags' bits.
            return (UInt16(parameters[1]), CGEventFlags(rawValue: UInt64(parameters[2])))
        }
    }

    private static func systemShortcut(_ shortcut: SystemShortcut, down: Bool) {
        guard let (code, flags) = shortcut.resolved else {
            if down { log.info("system shortcut \(shortcut.id, privacy: .public) is switched off in System Settings") }
            return
        }
        key(code, flags: flags, down: down)
    }
}

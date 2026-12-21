import Foundation

/// A physical control on the mouse that MX Tune can remap.
enum Control: String, CaseIterable, Identifiable, Codable {
    case middle, back, forward, gesture, modeShift, hapticPanel

    var id: String { rawValue }

    /// HID++ control ID (feature 0x1B04).
    var cid: UInt16 {
        switch self {
        case .middle: return 0x52
        case .back: return 0x53
        case .forward: return 0x56
        case .gesture: return 0xC3
        case .modeShift: return 0xC4
        case .hapticPanel: return 0x1A0
        }
    }

    var title: String {
        switch self {
        case .middle: return "Middle click"
        case .back: return "Back button"
        case .forward: return "Forward button"
        case .gesture: return "Gesture button"
        case .modeShift: return "Wheel mode button"
        case .hapticPanel: return "Haptic thumb panel"
        }
    }

    /// What the control does when it is diverted but the resolved action is `.native`
    /// (happens when only some apps override it).
    var nativeEquivalent: Action {
        switch self {
        case .middle: return .mouseButton(2)
        case .back: return .mouseButton(3)
        case .forward: return .mouseButton(4)
        case .gesture, .modeShift, .hapticPanel: return .nothing
        }
    }

    static func from(cid: UInt16) -> Control? { allCases.first { $0.cid == cid } }
}

struct Shortcut: Codable, Hashable {
    var keyCode: UInt16
    /// CGEventFlags raw value (modifier bits only).
    var modifiers: UInt64
    /// Human label, e.g. "⌘[".
    var display: String
}

enum Action: Codable, Hashable {
    /// Leave the control alone: the mouse does what it does without software.
    case native
    /// Swallow the press.
    case nothing
    /// Synthetic mouse button: 2 middle, 3 back, 4 forward.
    case mouseButton(Int)
    case shortcut(Shortcut)
    case missionControl, appExpose, showDesktop, spaceLeft, spaceRight

    static let back = Action.shortcut(Shortcut(keyCode: 33, modifiers: Mod.cmd, display: "⌘["))
    static let forward = Action.shortcut(Shortcut(keyCode: 30, modifiers: Mod.cmd, display: "⌘]"))

    var title: String {
        switch self {
        case .native: return "Default"
        case .nothing: return "Do nothing"
        case .mouseButton(2): return "Middle click"
        case .mouseButton(3): return "Mouse back button"
        case .mouseButton(4): return "Mouse forward button"
        case .mouseButton(let n): return "Mouse button \(n + 1)"
        case .shortcut(let s) where s == Action.back.shortcutValue: return "Back  ⌘["
        case .shortcut(let s) where s == Action.forward.shortcutValue: return "Forward  ⌘]"
        case .shortcut(let s): return "Shortcut  \(s.display)"
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show Desktop"
        case .spaceLeft: return "Previous Space"
        case .spaceRight: return "Next Space"
        }
    }

    /// SF Symbol for pickers.
    var symbol: String {
        switch self {
        case .native: return "arrow.uturn.backward"
        case .nothing: return "nosign"
        case .mouseButton: return "computermouse"
        case .shortcut: return "command"
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "macwindow.on.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spaceLeft: return "arrow.left.square"
        case .spaceRight: return "arrow.right.square"
        }
    }

    var shortcutValue: Shortcut? {
        if case .shortcut(let s) = self { return s }
        return nil
    }

    static let presets: [Action] = [
        .native, .nothing, .back, .forward,
        .mouseButton(2), .mouseButton(3), .mouseButton(4),
        .missionControl, .appExpose, .showDesktop, .spaceLeft, .spaceRight,
    ]
}

enum Mod {
    static let shift: UInt64 = 0x20000
    static let ctrl: UInt64 = 0x40000
    static let opt: UInt64 = 0x80000
    static let cmd: UInt64 = 0x100000
}

struct WheelSettings: Codable, Equatable {
    /// SmartShift on: the wheel frees itself when flicked faster than `sensitivity`.
    var smartShift: Bool
    /// 1...49, higher = harder flick needed to free-spin.
    var sensitivity: Int
    /// Ratchet resistance, 1...100.
    var force: Int
}

struct HapticSettings: Codable, Equatable {
    var enabled: Bool
    /// 1...100
    var level: Int
}

/// The three pointer speeds the shelf widget's pills pick from.
enum SpeedPreset: Int, CaseIterable, Identifiable {
    case slow, normal, fast

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .slow: return "Slow"
        case .normal: return "Normal"
        case .fast: return "Fast"
        }
    }
}

struct Config: Codable, Equatable {
    var dpi: Int?
    /// DPI for Slow, Normal and Fast, in that order. nil (and every config written before presets
    /// existed) means `defaultSpeedPresets`; read them through `speeds`.
    var speedPresets: [Int]?
    var wheel: WheelSettings?
    /// Lines every wheel notch scrolls, however slowly the wheel turns. nil = off: macOS reads the
    /// wheel itself, and its acceleration (or a smooth-scrolling app on top) shrinks a slow notch to
    /// a fraction of a line, so the page moves only every few notches. Read it through `notchLines`.
    var scrollLines: Int?
    var haptics: HapticSettings?
    /// Tick the haptic motor as the pointer moves across Droppy's Action Ring. nil = on.
    var ringTicks: Bool?
    var buttons: [String: Action]
    /// bundle ID → control → action. Wins over `buttons` while that app is frontmost.
    var appOverrides: [String: [String: Action]]

    /// Doublings around Logitech's 1000 DPI default: precise, everyday, across a big display.
    static let defaultSpeedPresets = [800, 1600, 3200]
    static let speedRange = 200...8000
    static let speedStep = 50
    static let scrollLinesRange = 1...10
    /// Where "Scroll every notch" starts when switched on.
    static let defaultScrollLines = 3

    /// Lines per notch while "Scroll every notch" is on, inside `scrollLinesRange`; nil while off.
    var notchLines: Int? {
        scrollLines.map { min(max($0, Self.scrollLinesRange.lowerBound), Self.scrollLinesRange.upperBound) }
    }

    /// Slow, Normal and Fast, always three, each inside `speedRange`.
    var speeds: [Int] {
        guard let p = speedPresets, p.count == SpeedPreset.allCases.count else { return Self.defaultSpeedPresets }
        return p.map { min(max($0, Self.speedRange.lowerBound), Self.speedRange.upperBound) }
    }

    func speed(_ preset: SpeedPreset) -> Int { speeds[preset.rawValue] }

    mutating func setSpeed(_ preset: SpeedPreset, to dpi: Int) {
        var p = speeds
        p[preset.rawValue] = dpi
        speedPresets = p
    }

    /// The preset `dpi` is set to, if any.
    func preset(matching dpi: Int?) -> SpeedPreset? {
        guard let dpi else { return nil }
        return SpeedPreset.allCases.first { speed($0) == dpi }
    }

    static let `default` = Config(
        dpi: nil,
        speedPresets: nil,
        wheel: nil,
        scrollLines: nil,
        haptics: nil,
        ringTicks: nil,
        buttons: [
            Control.back.rawValue: .back,
            Control.forward.rawValue: .forward,
            // Droppy's Action Ring listens for the forward mouse button.
            Control.gesture.rawValue: .mouseButton(4),
        ],
        appOverrides: editorOverrides
    )

    /// Code editors use ⌘[ / ⌘] for outdent/indent, so back/forward need their own shortcuts there.
    static let editorOverrides: [String: [String: Action]] = {
        let xcode: [String: Action] = [
            Control.back.rawValue: .shortcut(Shortcut(keyCode: 123, modifiers: Mod.ctrl | Mod.cmd, display: "⌃⌘←")),
            Control.forward.rawValue: .shortcut(Shortcut(keyCode: 124, modifiers: Mod.ctrl | Mod.cmd, display: "⌃⌘→")),
        ]
        let vscode: [String: Action] = [
            Control.back.rawValue: .shortcut(Shortcut(keyCode: 27, modifiers: Mod.ctrl, display: "⌃-")),
            Control.forward.rawValue: .shortcut(Shortcut(keyCode: 27, modifiers: Mod.ctrl | Mod.shift, display: "⌃⇧-")),
        ]
        return [
            "com.apple.dt.Xcode": xcode,
            "com.microsoft.VSCode": vscode,
            "com.todesktop.230313mzl4w4u92": vscode, // Cursor
        ]
    }()

    func action(for control: Control, app: String?) -> Action {
        if let app, let a = appOverrides[app]?[control.rawValue] { return a }
        return buttons[control.rawValue] ?? .native
    }

    /// A control is diverted if any app (or the global setting) wants something non-native.
    func needsDivert(_ control: Control) -> Bool {
        if action(for: control, app: nil) != .native { return true }
        return appOverrides.values.contains { ($0[control.rawValue] ?? .native) != .native }
    }

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MX Tune", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("config.json")
    }

    /// Set by preview renders (`--snapshot`, the screenshot tool). While set, `load()` returns it
    /// and `save()` writes nothing, so a render never shows or overwrites the user's own config file.
    static var preview: Config?

    /// The settings screenshots show: real-looking, nobody's in particular.
    static let sample: Config = {
        var c = Config.default
        c.dpi = 1600 // Normal
        c.wheel = WheelSettings(smartShift: true, sensitivity: 12, force: 65)
        c.haptics = HapticSettings(enabled: true, level: 75)
        c.buttons[Control.gesture.rawValue] = .missionControl
        return c
    }()

    static func load() -> Config {
        if let preview { return preview }
        guard let data = try? Data(contentsOf: fileURL),
              let c = try? JSONDecoder().decode(Config.self, from: data) else { return .default }
        return c
    }

    func save() {
        guard Config.preview == nil else { return }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) { try? data.write(to: Config.fileURL, options: .atomic) }
    }
}

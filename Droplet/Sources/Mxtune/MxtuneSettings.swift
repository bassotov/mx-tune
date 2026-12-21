import AppKit
import DroppyKit
import SwiftUI

extension MxtuneDroplet: SettingsPaneProviding {
    public func makeSettingsPane(context: SettingsPaneContext) -> AnyView {
        AnyView(MxtuneSettings(droplet: self))
    }

    public var settingsSearchEntries: [SettingsSearchEntry] {
        [
            SettingsSearchEntry(title: "Speed", keywords: ["dpi", "mouse", "pointer", "slow", "normal", "fast", "presets"]),
            SettingsSearchEntry(title: "SmartShift", keywords: ["scroll", "wheel", "ratchet"]),
            SettingsSearchEntry(title: "Scroll every notch", keywords: ["scroll", "wheel", "lines", "skip", "smooth"]),
            SettingsSearchEntry(title: "Haptic feedback", keywords: ["haptics", "vibration"]),
            SettingsSearchEntry(title: "Buttons", keywords: ["remap", "gesture", "back", "forward"]),
        ]
    }
}

/// Droppy draws the page header (icon, name, summary); this starts at the first setting.
private struct MxtuneSettings: View {
    @ObservedObject var droplet: MxtuneDroplet
    @State private var remapping: Control?
    @State private var dpi: Double = 1000
    @State private var speeds: [Double] = Config.defaultSpeedPresets.map(Double.init)
    @State private var sensitivity: Double = 10
    @State private var force: Double = 75
    @State private var scrollLines = Double(Config.defaultScrollLines)
    @State private var hapticLevel: Double = 45

    private var mouse: MouseManager { droplet.mouse }

    var body: some View {
        DropletSettingsPane {
            if mouse.deviceName == nil {
                DropletSettingsCard {
                    if let holder = mouse.heldElsewhere {
                        DropletControlRow(
                            title: "In use by \(holder)",
                            infoTip: "Only one copy of MX Tune can talk to the mouse. Quit the other one and this one takes over within a few seconds."
                        ) { EmptyView() }
                    } else {
                        DropletControlRow(
                            title: mouse.canReadMouse ? "Looking for your mouse…" : "Droppy needs Input Monitoring",
                            infoTip: "Turn the mouse on or move it to wake it. MX Tune talks to it over Bluetooth."
                        ) { EmptyView() }
                    }
                }
            } else {
                buttons
                speed
                wheel
                if mouse.hapticState != nil { haptics }
            }
        }
        .onAppear {
            mouse.reloadConfigFromDisk()
            sync()
        }
        .onChange(of: mouse.dpiInfo) { _, _ in sync() }
        .onChange(of: mouse.wheelState) { _, _ in sync() }
        .onChange(of: mouse.hapticState) { _, _ in sync() }
        .onChange(of: mouse.config) { _, _ in sync() }
    }

    // MARK: Sections

    /// The sketch, each button opening its menu on the spot as on the shelf, and a row per button.
    private var buttons: some View {
        DropletSettingsSection {
            settingsSectionHeader("Buttons")
        } content: {
            DropletSettingsCard {
                if mouse.controls.contains(.hapticPanel) {
                    MouseSketch(controls: mouse.controls, selected: $remapping, pressed: mouse.lastPressed,
                                accent: .accentColor) { control, face in
                        AnyView(DroppyKitLiquidMenuButton(
                            title: control.title,
                            items: {
                                remapping = control
                                return droplet.remapItems(for: control)
                            },
                            onClose: { if remapping == control { remapping = nil } },
                            label: { face }
                        ))
                    }
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    DropletSettingsDivider()
                }
                ForEach(mouse.controls) { control in
                    actionRow(control)
                    if control != mouse.controls.last { DropletSettingsDivider() }
                }
            }
        }
    }

    private func actionRow(_ control: Control) -> some View {
        DropletControlRow(title: control.title) {
            DropletLiquidMenuPicker(
                control.title,
                selection: Binding(
                    get: { mouse.config.buttons[control.rawValue] ?? .native },
                    set: { mouse.config.buttons[control.rawValue] = $0 }
                ),
                options: options(for: control)
            )
        }
    }

    private func options(for control: Control) -> [SettingsPickerOption<Action>] {
        var actions = Action.presets
        let current = mouse.config.buttons[control.rawValue] ?? .native
        if !actions.contains(current) { actions.append(current) }
        return actions.map { SettingsPickerOption(id: $0, title: $0.title, icon: $0.symbol) }
    }

    /// The speed now, and the three the shelf's Slow, Normal and Fast pills set.
    private var speed: some View {
        DropletSettingsSection {
            settingsSectionHeader("Speed")
        } content: {
            DropletSettingsCard {
                if let info = mouse.dpiInfo {
                    DropletSliderRow(
                        title: "Pointer speed",
                        value: "\(Int(dpi)) DPI",
                        binding: $dpi,
                        range: Double(info.min)...Double(info.max),
                        step: Double(info.step),
                        onEditingChanged: { editing in if !editing { mouse.setDPI(Int(dpi)) } }
                    )
                    DropletSettingsDivider()
                }
                ForEach(SpeedPreset.allCases) { preset in
                    DropletSliderRow(
                        title: preset.title,
                        value: "\(Int(speeds[preset.rawValue])) DPI",
                        binding: $speeds[preset.rawValue],
                        range: Double(Config.speedRange.lowerBound)...Double(Config.speedRange.upperBound),
                        step: Double(Config.speedStep),
                        onEditingChanged: { editing in if !editing { commit(preset) } }
                    )
                    if preset != SpeedPreset.allCases.last { DropletSettingsDivider() }
                }
            }
        }
    }

    /// One write: the preset, and the speed itself when the mouse is on that preset, so the pill
    /// the shelf shows stays chosen.
    private func commit(_ preset: SpeedPreset) {
        let value = Int(speeds[preset.rawValue])
        var config = mouse.config
        guard config.speed(preset) != value else { return }
        let isCurrent = config.preset(matching: mouse.currentDPI) == preset
        config.setSpeed(preset, to: value)
        if isCurrent { config.dpi = value }
        mouse.config = config
    }

    private var wheel: some View {
        DropletSettingsSection {
            settingsSectionHeader("Scroll wheel")
        } content: {
            DropletSettingsCard {
                DropletToggleRow(
                    title: "SmartShift",
                    subtitle: "The wheel spins free when you flick it.",
                    isOn: Binding(
                        get: { mouse.currentWheel.smartShift },
                        set: { on in mouse.updateWheel { $0.smartShift = on } }
                    )
                )
                if mouse.currentWheel.smartShift {
                    DropletSettingsDivider()
                    DropletSliderRow(
                        title: "Free-spin threshold",
                        value: "\(Int(sensitivity))",
                        binding: $sensitivity,
                        range: 1...50,
                        onEditingChanged: { editing in
                            if !editing { mouse.updateWheel { $0.sensitivity = Int(sensitivity) } }
                        }
                    )
                }
                DropletSettingsDivider()
                DropletSliderRow(
                    title: "Ratchet force",
                    value: "\(Int(force))%",
                    binding: $force,
                    range: 1...100,
                    onEditingChanged: { editing in
                        if !editing { mouse.updateWheel { $0.force = Int(force) } }
                    }
                )
                if mouse.canScrollEveryNotch {
                    DropletSettingsDivider()
                    DropletToggleRow(
                        title: "Scroll every notch",
                        subtitle: "Each notch scrolls the same distance, however slowly you turn the wheel.",
                        isOn: Binding(
                            get: { mouse.config.scrollLines != nil },
                            set: { mouse.config.scrollLines = $0 ? Int(scrollLines) : nil }
                        )
                    )
                    if mouse.config.scrollLines != nil {
                        DropletSettingsDivider()
                        DropletSliderRow(
                            title: "Lines per notch",
                            value: "\(Int(scrollLines))",
                            binding: $scrollLines,
                            range: Double(Config.scrollLinesRange.lowerBound)...Double(Config.scrollLinesRange.upperBound),
                            onEditingChanged: { editing in
                                if !editing { mouse.config.scrollLines = Int(scrollLines.rounded()) }
                            }
                        )
                    }
                }
            }
        }
    }

    private var haptics: some View {
        DropletSettingsSection {
            settingsSectionHeader("Haptics")
        } content: {
            DropletSettingsCard {
                DropletToggleRow(
                    title: "Haptic feedback",
                    isOn: Binding(
                        get: { mouse.currentHaptics.enabled },
                        set: { on in mouse.updateHaptics { $0.enabled = on } }
                    )
                )
                if mouse.currentHaptics.enabled {
                    DropletSettingsDivider()
                    DropletSliderRow(
                        title: "Strength",
                        value: "\(Int(hapticLevel))%",
                        binding: $hapticLevel,
                        range: 1...100,
                        onEditingChanged: { editing in
                            guard !editing else { return }
                            mouse.updateHaptics { $0.level = Int(hapticLevel) }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { mouse.previewHaptic() }
                        }
                    )
                    DropletSettingsDivider()
                    DropletToggleRow(
                        title: "Tick across the Action Ring",
                        subtitle: "A light tap as the pointer moves between ring actions.",
                        isOn: Binding(
                            get: { mouse.config.ringTicks ?? true },
                            set: { mouse.config.ringTicks = $0 }
                        )
                    )
                }
            }
        }
    }

    private func sync() {
        if let current = mouse.currentDPI { dpi = Double(current) }
        speeds = mouse.config.speeds.map(Double.init)
        sensitivity = Double(mouse.currentWheel.sensitivity)
        force = Double(mouse.currentWheel.force)
        scrollLines = Double(mouse.config.notchLines ?? Config.defaultScrollLines)
        hapticLevel = Double(mouse.currentHaptics.level)
    }
}

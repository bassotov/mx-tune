//
//  MxtuneWidget.swift
//  Mxtune
//
//  The shelf widget: where MX Tune is used day to day. Alone on the shelf it is the mouse, drawn
//  as the header's simple pill (tap a button to remap it, in Droppy's Liquid menu on the spot),
//  the speed pills and the haptics switch. In a row it is the DPI, the battery and the haptics switch. Everything
//  else (the preset values, the wheel, haptic strength) is on the settings page the gear opens.
//

import DroppyKit
import SwiftUI

struct MxtuneWidget: View {
    @ObservedObject var droplet: MxtuneDroplet
    /// The button whose menu is open, drawn in the accent on the mouse until the menu closes.
    @State private var remapping: Control?
    @Environment(\.dropletWidgetLayout) private var layout

    /// `remapping` draws a button as its menu draws it while open (the screenshot tool).
    init(droplet: MxtuneDroplet, remapping: Control? = nil) {
        self.droplet = droplet
        _remapping = State(initialValue: remapping)
    }

    private var mouse: MouseManager { droplet.mouse }
    private var metrics: DroppyWidgetMetrics { layout?.metrics ?? .single }
    private var adaptive: Bool { layout?.usesAdaptiveForegrounds ?? false }
    /// The widget's own colour: the chosen speed, the haptics switch while it is on, the button
    /// being remapped. The system accent, so it follows the user.
    private let accent = Color.accentColor

    var body: some View {
        DropletWidgetComposition {
            ShelfWidgetScaffold(title) {
                headerControls
            } content: {
                if mouse.deviceName == nil {
                    notConnected
                } else {
                    single
                }
            }
        } split: {
            ShelfWidgetScaffold(title) {
                if mouse.hapticState != nil { hapticsButton }
            } content: {
                split
            }
        }
    }

    private var title: String { mouse.deviceName ?? "MX Tune" }

    // MARK: Header

    /// Battery and the gear. Where the bands beside the camera are too narrow for both, the gear
    /// stays and the battery goes; the traits declare the extent with it, so that is the rare case.
    private var headerControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: metrics.controlSpacing) {
                battery
                settingsButton
            }
            settingsButton
        }
    }

    @ViewBuilder private var battery: some View {
        if let level = mouse.battery {
            HStack(spacing: DroppySpacing.xs) {
                Image(systemName: Self.batterySymbol(level))
                Text(verbatim: "\(level)%")
            }
            .droppyWidgetText(.secondary)
            .monospacedDigit()
            .fixedSize()
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(verbatim: String(dropletLocalized: "Battery") + " \(level)%"))
        }
    }

    private static func batterySymbol(_ level: Int) -> String {
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private var settingsButton: some View {
        Button("MX Tune settings", systemImage: "gearshape") { droplet.openSettings() }
            .labelStyle(.iconOnly)
            .help(String(dropletLocalized: "MX Tune settings"))
    }

    // MARK: Alone

    private var single: some View {
        let gap = DroppyWidgetMetrics.recessedCardSpacing(compact: false)
        return HStack(alignment: .top, spacing: gap) {
            ShelfWidgetRecessedCard(padding: DroppySpacing.sm) {
                buttons
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxHeight: .infinity)
            VStack(spacing: gap) {
                speedCard
                if mouse.hapticState != nil { hapticsCard }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The mouse, each button a Liquid menu of actions that opens on the spot.
    private var buttons: some View {
        MouseSketch(
            controls: mouse.controls,
            selected: $remapping,
            pressed: mouse.lastPressed,
            accent: accent
        ) { control, face in
            AnyView(remapButton(control) { face })
        }
    }

    private func remapButton<Label: View>(_ control: Control, @ViewBuilder label: @escaping () -> Label) -> some View {
        DroppyKitLiquidMenuButton(
            title: control.title,
            items: {
                remapping = control
                return droplet.remapItems(for: control)
            },
            onClose: {
                if remapping == control { remapping = nil }
            },
            label: label
        )
        .accessibilityLabel(Text(verbatim: control.title))
        .accessibilityValue(Text(verbatim: action(for: control).title))
    }

    private func action(for control: Control) -> Action {
        mouse.config.buttons[control.rawValue] ?? .native
    }

    private var speedCard: some View {
        let current = mouse.currentDPI
        let chosen = mouse.config.preset(matching: current)
        return ShelfWidgetRecessedCard {
            VStack(alignment: .leading, spacing: metrics.rowSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: DroppySpacing.md) {
                    DropletText("Speed").droppyWidgetText(.title)
                    Spacer(minLength: 0)
                    Text(verbatim: current.map { "\($0) DPI" } ?? "—")
                        .droppyWidgetText(.secondary)
                        .monospacedDigit()
                }
                HStack(spacing: DroppyWashChoiceButtonStyle.spacing) {
                    ForEach(SpeedPreset.allCases) { preset in
                        Button(String(dropletLocalized: preset.title)) {
                            mouse.setDPI(mouse.config.speed(preset))
                        }
                        .buttonStyle(DroppyWashChoiceButtonStyle(
                            isSelected: chosen == preset,
                            accent: accent,
                            usesAdaptiveForegrounds: adaptive
                        ))
                        .help("\(mouse.config.speed(preset)) DPI")
                        .accessibilityValue(Text(verbatim: "\(mouse.config.speed(preset)) DPI"))
                    }
                }
                .disabled(mouse.dpiInfo == nil)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    /// The strengths the shelf offers, after Off. Settings keeps the fine slider.
    private static let hapticLevels = [25, 50, 75, 100]

    /// Mirrors the Speed card: title and value on top, then Off and four strengths drawn as waves.
    private var hapticsCard: some View {
        let haptics = mouse.currentHaptics
        return ShelfWidgetRecessedCard {
            VStack(alignment: .leading, spacing: metrics.rowSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: DroppySpacing.md) {
                    DropletText("Haptics").droppyWidgetText(.title)
                    Spacer(minLength: 0)
                    Text(verbatim: haptics.enabled ? "\(haptics.level)%" : String(dropletLocalized: "Off"))
                        .droppyWidgetText(.secondary)
                        .monospacedDigit()
                }
                HStack(spacing: DroppyWashChoiceButtonStyle.spacing) {
                    hapticChoice(level: nil, isSelected: !haptics.enabled)
                    ForEach(Self.hapticLevels, id: \.self) { level in
                        hapticChoice(level: level, isSelected: haptics.enabled && haptics.level == level)
                    }
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxHeight: .infinity)
    }

    /// One strength as three stacked waves: flat lines for Off, then taller waves up to strong.
    private func hapticChoice(level: Int?, isSelected: Bool) -> some View {
        let fill = Double(level ?? 0) / 100
        let name = level.map { "\($0)%" } ?? String(dropletLocalized: "Off")
        return Button {
            mouse.updateHaptics { h in
                if let level { h.enabled = true; h.level = level } else { h.enabled = false }
            }
            if level != nil { mouse.previewHaptic() }
        } label: {
            HapticWaves(amplitude: fill)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 14, height: 12)
                .accessibilityLabel(Text(verbatim: name))
        }
        .buttonStyle(DroppyWashChoiceButtonStyle(
            isSelected: isSelected,
            accent: accent,
            isIconOnly: true,
            usesAdaptiveForegrounds: adaptive
        ))
        .help(level == nil ? String(dropletLocalized: "Haptics off") : "\(String(dropletLocalized: "Strength")) \(name)")
    }

    /// One disc that takes the accent while haptic feedback is on, at the size of where it is.
    private var hapticsButton: some View {
        let on = mouse.currentHaptics.enabled
        return Button(on ? "Turn haptics off" : "Turn haptics on", systemImage: on ? "waveform" : "waveform.slash") {
            mouse.updateHaptics { $0.enabled.toggle() }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(DroppyWashButtonStyle(tone: on ? .accent(accent) : .neutral))
        .help(String(dropletLocalized: on ? "Haptic feedback is on" : "Haptic feedback is off"))
        .accessibilityValue(Text(verbatim: String(dropletLocalized: on ? "On" : "Off")))
    }

    @ViewBuilder
    private var notConnected: some View {
        if let holder = mouse.heldElsewhere {
            ShelfWidgetEmptyState(
                "The MX Tune app has your mouse",
                systemImage: "computermouse",
                message: "Quit \(holder) from its menu bar icon to use it here."
            )
        } else {
            ShelfWidgetEmptyState(
                mouse.canReadMouse ? "Looking for your mouse" : "Droppy needs Input Monitoring",
                systemImage: "computermouse",
                message: mouse.canReadMouse ? "Turn it on or move it to wake it." : "Allow it in MX Tune's settings.",
                action: .init("Open settings", systemImage: "gearshape") { droplet.openSettings() }
            )
        }
    }

    // MARK: In a row

    private var split: some View {
        HStack(alignment: .firstTextBaseline, spacing: DroppySpacing.xsm) {
            if let dpi = mouse.currentDPI, mouse.deviceName != nil {
                ShelfWidgetReadout("\(dpi)")
                DropletText("DPI").droppyWidgetText(.caption)
            } else {
                DropletText("Not connected").droppyWidgetText(.secondary)
            }
            Spacer(minLength: DroppySpacing.sm)
            battery
        }
        .lineLimit(1)
    }
}

/// Three stacked wavy lines whose height grows with `amplitude` (0 is three flat lines).
struct HapticWaves: Shape {
    var amplitude: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let rows = 3
        let gap = rect.height / CGFloat(rows)
        let height = gap * 0.42 * CGFloat(amplitude)
        let steps = 48
        for row in 0..<rows {
            let midY = rect.minY + gap * (CGFloat(row) + 0.5)
            for step in 0...steps {
                let t = CGFloat(step) / CGFloat(steps)
                let point = CGPoint(x: rect.minX + t * rect.width,
                                    y: midY - sin(t * 2 * .pi * 2) * height)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        return path
    }
}

import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject private var mouse = MouseManager.shared
    @State private var dpi: Double = 1000
    @State private var sensitivity: Double = 10
    @State private var force: Double = 75
    @State private var scrollLines = Double(Config.defaultScrollLines)
    @State private var hapticLevel: Double = 45
    @State private var selected: Control = .gesture
    @State private var recording: Control?
    @State private var keyMonitor: Any?
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private static let droppyInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "iordv.Droppy") != nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if mouse.deviceName != nil {
                buttonsCard
                pointerSection
                wheelSection
                if mouse.hapticState != nil { hapticSection }
            }
            permissions
            if let error = mouse.error {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            footer
        }
        .padding(16)
        .frame(width: 380)
        .background(Theme.panel)
        .onAppear {
            mouse.reloadConfigFromDisk()
            syncFromDevice()
        }
        .onDisappear(perform: stopRecording)
        .onChange(of: mouse.dpiInfo) { _, _ in syncFromDevice() }
        .onChange(of: mouse.wheelState) { _, _ in syncFromDevice() }
        .onChange(of: mouse.hapticState) { _, _ in syncFromDevice() }
        .onChange(of: mouse.lastPressed) { _, pressed in
            // Pressing a remapped button selects it.
            if let pressed, recording == nil { selected = pressed }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(mouse.deviceName ?? "MX Tune")
                    .font(.system(size: 17, weight: .semibold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(mouse.deviceName == nil ? Color.orange : Color.green)
                        .frame(width: 7, height: 7)
                    Text(mouse.deviceName != nil ? "Connected"
                         : mouse.heldElsewhere.map { "In use by \($0)" } ?? "Looking for your mouse…")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let b = mouse.battery {
                Label("\(b)%", systemImage: batteryIcon(b))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Theme.card))
            }
        }
        .padding(.horizontal, 4)
    }

    // MARK: Buttons (mouse hero)

    private var buttonsCard: some View {
        VStack(spacing: 0) {
            if mouse.controls.contains(.hapticPanel) {
                MouseSketch(controls: mouse.controls, selected: $selected, pressed: mouse.lastPressed)
                    .frame(width: 316, height: 210)
                    .background { TraceOverlay() }
                    .padding(.top, 14)
                    .padding(.bottom, 4)
                Text("Click a button to remap it")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, 10)
                Divider()
                actionRow(for: mouse.controls.contains(selected) ? selected : mouse.controls.first ?? .gesture)
            } else {
                // Mice without artwork get a plain list.
                _VariadicView.Tree(ListRows()) {
                    ForEach(mouse.controls) { actionRow(for: $0) }
                }
            }
        }
        .background {
            RoundedRectangle(cornerRadius: Theme.cardRadius + 4, style: .continuous)
                .fill(Theme.hero)
                .overlay(DotGrid().clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius + 4, style: .continuous)))
        }
    }

    private func actionRow(for control: Control) -> some View {
        Row(control.title) {
            if recording == control {
                Text("Press keys…").foregroundStyle(.secondary)
                Button("Cancel", action: stopRecording).buttonStyle(PillButtonStyle())
            } else {
                actionMenu(for: control)
            }
        }
        .font(.system(size: 13, weight: .medium))
    }

    private func actionMenu(for control: Control) -> some View {
        let current = mouse.config.buttons[control.rawValue] ?? .native
        var options = Action.presets
        if !options.contains(current) { options.append(current) }
        return Menu {
            ForEach(options, id: \.self) { action in
                Button {
                    mouse.config.buttons[control.rawValue] = action
                } label: {
                    if action == current { Label(action.title, systemImage: "checkmark") } else { Text(action.title) }
                }
            }
            Divider()
            Button("Record shortcut…") { startRecording(control) }
        } label: {
            ValueMenuLabel(text: current.title)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: Sections

    private var pointerSection: some View {
        CardSection("Pointer") {
            if let info = mouse.dpiInfo {
                SliderRow(label: "Speed", value: $dpi,
                          range: Double(info.min)...Double(info.max), step: Double(info.step),
                          format: { "\(Int($0)) DPI" },
                          commit: { mouse.config.dpi = Int(dpi) })
            }
        }
    }

    private var wheelSection: some View {
        CardSection("Scroll wheel") {
            SwitchRow(label: "SmartShift", isOn: Binding(
                get: { currentWheel.smartShift },
                set: { on in updateWheel { $0.smartShift = on } }
            ))
            if currentWheel.smartShift {
                SliderRow(label: "Free-spin threshold", value: $sensitivity, range: 1...50, step: 1,
                          format: { "\(Int($0))" },
                          commit: { updateWheel { $0.sensitivity = Int(sensitivity) } })
            }
            SliderRow(label: "Ratchet force", value: $force, range: 1...100, step: 1,
                      format: { "\(Int($0))%" },
                      commit: { updateWheel { $0.force = Int(force) } })
            if mouse.canScrollEveryNotch {
                SwitchRow(label: "Scroll every notch", isOn: Binding(
                    get: { mouse.config.scrollLines != nil },
                    set: { mouse.config.scrollLines = $0 ? Int(scrollLines) : nil }
                ))
                if mouse.config.scrollLines != nil {
                    SliderRow(label: "Lines per notch", value: $scrollLines,
                              range: Double(Config.scrollLinesRange.lowerBound)...Double(Config.scrollLinesRange.upperBound),
                              step: 1, format: { "\(Int($0))" },
                              commit: { mouse.config.scrollLines = Int(scrollLines) })
                }
            }
        }
    }

    private var hapticSection: some View {
        CardSection("Haptics") {
            SwitchRow(label: "Haptic feedback", isOn: Binding(
                get: { currentHaptics.enabled },
                set: { on in updateHaptics { $0.enabled = on } }
            ))
            if currentHaptics.enabled {
                SliderRow(label: "Strength", value: $hapticLevel, range: 1...100, step: 1,
                          format: { "\(Int($0))%" },
                          commit: { updateHaptics { $0.level = Int(hapticLevel) }; previewSoon() })
                if Self.droppyInstalled {
                    SwitchRow(label: "Tick across Droppy's Action Ring", isOn: Binding(
                        get: { mouse.config.ringTicks ?? true },
                        set: { mouse.config.ringTicks = $0 }
                    ))
                }
            }
        }
    }

    @ViewBuilder private var permissions: some View {
        if !mouse.canReadMouse || !mouse.trusted {
            CardSection("Permissions") {
                if !mouse.canReadMouse {
                    permissionRow("Input Monitoring", why: "Lets MX Tune talk to your mouse", pane: "Privacy_ListenEvent")
                }
                if !mouse.trusted {
                    permissionRow("Accessibility", why: "Lets buttons send shortcuts and clicks", pane: "Privacy_Accessibility")
                }
            }
        }
    }

    private func permissionRow(_ title: String, why: String, pane: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                Text(why).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Open") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.accent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Toggle("Open at login", isOn: $launchAtLogin)
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .controlSize(.small)
                .font(.system(size: 12))
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            Spacer()
            Button("Config file") {
                NSWorkspace.shared.activateFileViewerSelecting([Config.fileURL])
            }
            .help("Per-app overrides live in config.json")
            Button("Quit") { NSApp.terminate(nil) }
        }
        .buttonStyle(PillButtonStyle())
        .padding(.horizontal, 4)
    }

    // MARK: State helpers

    private var currentWheel: WheelSettings {
        if let w = mouse.config.wheel { return w }
        let s = mouse.wheelState
        let threshold = s?.threshold ?? 10
        return WheelSettings(smartShift: threshold < 0xFF,
                             sensitivity: threshold < 0xFF ? max(1, threshold) : 10,
                             force: s?.force ?? 75)
    }

    private func updateWheel(_ change: (inout WheelSettings) -> Void) {
        var w = currentWheel
        change(&w)
        mouse.config.wheel = w
    }

    private var currentHaptics: HapticSettings {
        if let h = mouse.config.haptics { return h }
        let s = mouse.hapticState
        return HapticSettings(enabled: s?.enabled ?? true, level: max(1, s?.level ?? 45))
    }

    private func updateHaptics(_ change: (inout HapticSettings) -> Void) {
        var h = currentHaptics
        change(&h)
        mouse.config.haptics = h
    }

    /// Plays after the new level has been written.
    private func previewSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { mouse.previewHaptic() }
    }

    private func syncFromDevice() {
        if let info = mouse.dpiInfo { dpi = Double(mouse.config.dpi ?? info.current) }
        sensitivity = Double(currentWheel.sensitivity)
        force = Double(currentWheel.force)
        scrollLines = Double(mouse.config.notchLines ?? Config.defaultScrollLines)
        hapticLevel = Double(currentHaptics.level)
    }

    private func batteryIcon(_ percent: Int) -> String {
        switch percent {
        case ..<15: return "battery.0percent"
        case ..<40: return "battery.25percent"
        case ..<65: return "battery.50percent"
        case ..<90: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    // MARK: Shortcut recording

    private func startRecording(_ control: Control) {
        stopRecording()
        recording = control
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 { stopRecording(); return nil } // esc cancels
            let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let shortcut = Shortcut(keyCode: event.keyCode,
                                    modifiers: UInt64(mods.rawValue),
                                    display: Self.symbols(mods) + Self.keyName(event))
            mouse.config.buttons[control.rawValue] = .shortcut(shortcut)
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
        recording = nil
    }

    private static func symbols(_ m: NSEvent.ModifierFlags) -> String {
        (m.contains(.control) ? "⌃" : "") + (m.contains(.option) ? "⌥" : "")
            + (m.contains(.shift) ? "⇧" : "") + (m.contains(.command) ? "⌘" : "")
    }

    private static let specialKeys: [UInt16: String] = [
        123: "←", 124: "→", 125: "↓", 126: "↑", 36: "↩", 48: "⇥", 49: "Space", 51: "⌫",
        117: "⌦", 115: "Home", 119: "End", 116: "PgUp", 121: "PgDn",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]

    private static func keyName(_ e: NSEvent) -> String {
        specialKeys[e.keyCode] ?? (e.charactersIgnoringModifiers ?? "?").uppercased()
    }
}

private struct ListRows: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(spacing: 0) {
            ForEach(children) { child in
                child
                if child.id != children.last?.id { Divider().padding(.leading, 14) }
            }
        }
    }
}

// MARK: - Tracing aid

/// `MXTUNE_TRACE=/path/photo.png` puts the reference photo under the sketch (snapshot mode only).
private struct TraceOverlay: View {
    var body: some View {
        if let path = ProcessInfo.processInfo.environment["MXTUNE_TRACE"], let img = NSImage(contentsOfFile: path) {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).opacity(0.35)
        }
    }
}

//
//  MxtuneDroplet.swift
//  Mxtune
//
//  MX Tune as a Droppy droplet. The mouse code (HID++, remapping, ring haptics)
//  is shared with the standalone app through symlinked sources; this file only
//  ties it to Droppy's lifecycle and surfaces.
//

import AppKit
import Combine
import DroppyKit
import SwiftUI

/// The class Droppy's loader instantiates, named in the bundle's
/// `NSPrincipalClass`. Keep it empty: it runs before the host is ready.
@objc(MxtunePrincipal)
public final class MxtunePrincipal: NSObject, DropletPrincipal {
    public override init() { super.init() }

    @MainActor public func makeDroplet() -> AnyObject { MxtuneDroplet() }
}

@MainActor
public final class MxtuneDroplet: NSObject, ObservableObject, Droplet {
    /// Must equal `DroppyDropletID` in the bundle's Info.plist and `id` in droplet.json.
    public nonisolated static let id: DropletID = "mxtune"

    let mouse = MouseManager.shared
    private var host: DropletHost?
    private var relay: AnyCancellable?

    public func activate(host: DropletHost) throws {
        self.host = host
        // Views observe the droplet; forward the mouse's changes to them.
        relay = mouse.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        mouse.start()
        host.log.info("MX Tune activated")
    }

    /// Droppy's Settings, on this droplet's page.
    func openSettings() {
        _ = host?.workspace.openSettings()
    }

    public func deactivate() {
        // Hands every button back to the mouse, closes it, ends the HID thread,
        // removes the pointer monitors and every observer.
        mouse.stop()
        relay = nil
        host = nil
    }
}

// MARK: - Remapping

extension MxtuneDroplet {
    /// Every action, its symbol in front, the current one checked. Spaces and the synthetic mouse
    /// buttons sit in submenus, so the menu opens short enough to stay on screen below the shelf.
    func remapItems(for control: Control) -> [DropletLiquidMenuItem] {
        let mouse = self.mouse
        let current = mouse.config.buttons[control.rawValue] ?? .native
        func item(_ action: Action, beginsGroup: Bool = false) -> DropletLiquidMenuItem {
            DropletLiquidMenuItem(
                id: "\(control.rawValue).\(action.title)",
                title: action.title,
                systemImage: action.symbol,
                isSelected: action == current,
                beginsGroup: beginsGroup
            ) {
                mouse.config.buttons[control.rawValue] = action
            }
        }
        let spaces: [Action] = [.spaceLeft, .spaceRight]
        let mouseButtons: [Action] = [.mouseButton(2), .mouseButton(3), .mouseButton(4)]
        var items: [DropletLiquidMenuItem] = [
            item(.native),
            item(.nothing),
            item(.back, beginsGroup: true),
            item(.forward),
            item(.missionControl, beginsGroup: true),
            item(.appExpose),
            item(.showDesktop),
            DropletLiquidMenuItem(
                id: "\(control.rawValue).spaces",
                title: String(dropletLocalized: "Spaces"),
                systemImage: "square.split.2x1",
                isSelected: spaces.contains(current),
                beginsGroup: true,
                children: spaces.map { item($0) }
            ),
            DropletLiquidMenuItem(
                id: "\(control.rawValue).mouseButtons",
                title: String(dropletLocalized: "Mouse button"),
                systemImage: "computermouse",
                isSelected: mouseButtons.contains(current),
                children: mouseButtons.map { item($0) }
            ),
        ]
        // A shortcut set in config.json by hand stays pickable.
        if !Action.presets.contains(current) { items.append(item(current, beginsGroup: true)) }
        return items
    }
}

// MARK: - Shelf widget

extension MxtuneDroplet: ShelfWidgetCompositionProviding {
    public var widgetDescriptors: [ShelfWidgetDescriptor] {
        [
            ShelfWidgetDescriptor(
                id: "mxtune",
                title: "MX Tune",
                systemImage: "computermouse",
                layoutTraits: ShelfWidgetLayoutTraits(
                    // Content heights; Droppy adds its insets. Alone: the 34pt header, the
                    // section gap and a 156pt row of cards (the sketch beside speed and haptics).
                    single: ShelfWidgetModeSize(width: 460, contentHeight: 200),
                    // In a row: the header and one line (DPI and battery).
                    split: ShelfWidgetModeSize(width: 210, contentHeight: 64),
                    header: Self.header
                ),
                searchKeywords: ["mouse", "dpi", "speed", "haptics", "remap", "logitech"]
            )
        ]
    }

    /// ShelfWidgetHeader's row, with the extent of its trailing half: the battery ("100%" beside
    /// its glyph) and the gear. Declared whole, so the row wraps beside the camera only where the
    /// battery fits too, and hangs under the camera otherwise.
    static let header: ShelfWidgetHeaderTraits = {
        let m = DroppyWidgetMetrics.single
        let font = NSFont.monospacedDigitSystemFont(ofSize: m.secondaryTextSize, weight: .regular)
        let percent = ("100%" as NSString).size(withAttributes: [.font: font]).width
        let glyph = m.secondaryTextSize * 2.2 // the battery symbol is about twice as wide as tall
        let trailing = ceil(glyph + DroppySpacing.xs + percent + m.controlSpacing + m.headerControlSize)
        return ShelfWidgetHeaderTraits(
            height: ShelfWidgetHeaderTraits.standard.height,
            besideExtent: max(trailing, ShelfWidgetHeaderTraits.standard.besideExtent)
        )
    }()

    public func makeWidgetContent(_ id: ShelfWidgetID, layout: ShelfWidgetLayout) -> AnyView {
        AnyView(MxtuneWidget(droplet: self))
    }

    public func makeWidgetSettingsPopover(_ id: ShelfWidgetID) -> AnyView? { nil }
}

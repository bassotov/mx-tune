import AppKit
import DroppyKit
import SwiftUI

/// Renders each surface on its own, with the sample state, into PNGs: the raw captures the
/// compositor frames. Nothing here talks to a mouse, asks for a permission or reads the user's
/// config: `MouseManager.loadPreview()` swaps in `Config.sample` first, and the droplet is never
/// activated, so its HID thread never starts.
@MainActor
enum Capture {
    struct Options {
        var dark = true
        /// Pixels per point. 4 keeps text sharp when a scene shows a surface larger than life.
        var scale: CGFloat = 4
        /// The settings column's width, in points: Droppy's settings page at a typical window size.
        var paneWidth: CGFloat = 620
    }

    static func run(into directory: URL, options: Options) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        _ = MouseManager.loadPreview()
        let droplet = MxtuneDroplet()
        var overlays: [String: RawMeta.Overlay] = [:]

        try write("settings-pane", directory) {
            // Taller than the pane ever is; the compositor finds the content and its sections.
            Snapshot.render(PaneStill(droplet: droplet, width: options.paneWidth),
                            size: CGSize(width: options.paneWidth, height: 1600), dark: options.dark, scale: options.scale)
        }
        try write("shelf-notch", directory) {
            Snapshot.render(NotchShelfStill(droplet: droplet), dark: true, scale: options.scale)
        }
        try write("shelf-island", directory) {
            Snapshot.render(IslandShelfStill(droplet: droplet), dark: true, scale: options.scale)
        }
        // The gesture button's remap menu open: the shelf with the button drawn as it is while its
        // menu is up, and the menu's rows on their own, for the compositor to lay on Droppy's glass.
        let anchor = AnchorBox()
        try write("shelf-notch-remap", directory) {
            Snapshot.render(NotchShelfStill(droplet: droplet, remapping: .gesture, anchor: anchor), dark: true, scale: options.scale)
        }
        let menu = LiquidMenuStill(items: droplet.remapItems(for: .gesture))
        try write("remap-menu", directory) {
            Snapshot.render(menu, dark: true, scale: options.scale)
        }
        guard let control = anchor.rect else { throw ShotError("the sketch never reported where the gesture button is") }
        // Where the harness puts a menu opened from a control: below it, 4pt clear, its trailing
        // edge on the control's.
        let size = menu.size
        overlays["shelf-notch-remap"] = RawMeta.Overlay(
            image: "remap-menu",
            x: control.maxX - size.width, y: control.maxY + 4,
            width: size.width, height: size.height,
            radius: LiquidMenuStill.cornerRadius
        )
        try write("menubar-panel", directory) {
            Snapshot.render(SettingsView(), dark: options.dark, scale: options.scale)
        }
        let meta = try JSONEncoder().encode(RawMeta(scale: options.scale, overlays: overlays))
        try meta.write(to: directory.appendingPathComponent("captures.json"), options: .atomic)
    }

    private static func write(_ name: String, _ directory: URL, _ render: () -> NSBitmapImageRep?) throws {
        let url = directory.appendingPathComponent("\(name).png")
        guard let rep = render(), let png = rep.representation(using: .png, properties: [:]) else {
            throw ShotError("could not render \(name)")
        }
        try png.write(to: url, options: .atomic)
        print("  raw \(url.lastPathComponent)  \(rep.pixelsWide)×\(rep.pixelsHigh)")
    }
}

// MARK: - Settings pane

/// The droplet's settings pane the way Droppy mounts a native pane: inside a grouped Form on the
/// settings window's paper, without the page header, sidebar or harness bar around it.
private struct PaneStill: View {
    let droplet: MxtuneDroplet
    let width: CGFloat

    var body: some View {
        Form {
            droplet.makeSettingsPane(context: SettingsPaneContext(presentation: .dropletDetail, preferredContentWidth: width))
                .dropletSettingsButton()
        }
        .formStyle(.grouped)
        .buttonStyle(DropletSettingsButtonStyle())
        .scrollContentBackground(.hidden)
        .scrollIndicators(.never)
        .contentMargins(.top, 8, for: .scrollContent)
        .background(Color(nsColor: Self.paper))
        .droppyAccent()
    }

    /// Droppy's settings window paper: the system window colour with a touch of ultramarine.
    static let paper = NSColor(name: nil) { appearance in
        let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        var resolved = NSColor.windowBackgroundColor
        appearance.performAsCurrentDrawingAppearance {
            let base = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? .windowBackgroundColor
            let amount: CGFloat = dark ? 0.04 : 0.025 // Droppy's window paper tint
            resolved = base.blended(withFraction: amount, of: NSColor(srgbRed: 18 / 255, green: 25 / 255, blue: 237 / 255, alpha: 1)) ?? base
        }
        return resolved
    }
}

// MARK: - Shelf widget in the notch

/// The widget alone on the shelf of a notched MacBook, its header row wrapped beside the camera
/// the way Droppy draws it there: Droppy's notch silhouette, black, flush with the top edge, the
/// camera housing (black on black) between the header's halves. The geometry is the harness's
/// (`HarnessNotchWrapGeometry`), built from DroppyKit's public metrics, so it follows the SDK.
private struct NotchShelfStill: View {
    let droplet: MxtuneDroplet
    var remapping: Control?
    var anchor: AnchorBox?

    /// The notch the harness simulates; a MacBook's housing is about this wide.
    static let notchWidth: CGFloat = 200

    var body: some View {
        let traits = droplet.widgetDescriptors[0].layoutTraits
        let classic = CGSize(
            width: max(traits.preferredSoloWidth ?? 460, DroppyShellMetrics.shelfMinimumSoloCardWidth(usesNotchStyle: true)),
            height: traits.single?.initialContentHeight ?? DroppyShellMetrics.shelfWidgetStandardContentHeight
        )
        let geometry = Self.wrapped(classic: classic,
                                    headerHeight: traits.notchWrap?.headerHeight ?? ShelfWidgetHeaderTraits.standard.height)
        let context = ShelfWidgetContext(
            availableSize: geometry.card, isPaired: false, placement: .solo, isCompact: false,
            isShelfTransitioning: false, isPreview: false, surface: .builtInNotch,
            usesIslandCurvature: false, usesAdaptiveForegrounds: false, notchWrap: geometry.wrap
        )
        let shell = DroppyNotchShellShape(topCornerRadius: DroppyShellMetrics.expandedNotchTopRadius,
                                          bottomRadius: DroppyShellMetrics.expandedShelfCornerRadius)

        // A wrapped card is clipped square (DesignGuidelines, "Classic widgets").
        DropletWidgetBox(layout: context.layout, contentInsets: context.contentInsets) {
            MxtuneWidget(droplet: droplet, remapping: remapping)
        }
        .environment(\.dropletWidgetIsVisible, true)
        .droppyAccent()
        .frame(width: geometry.card.width, height: geometry.card.height)
        .clipped()
        .padding(geometry.insets)
        .environment(\.colorScheme, .dark)
        .background { shell.fill(Color.black) }
        .clipShape(shell)
        .fixedSize()
        .overlayPreferenceValue(SketchControlBounds.self) { anchors in
            GeometryReader { proxy in
                Color.clear.onAppear {
                    if let a = anchors[.gesture] { anchor?.rect = proxy[a] }
                }
            }
        }
    }

    struct Geometry {
        var wrap: ShelfWidgetNotchWrap
        var card: CGSize
        var insets: EdgeInsets
    }

    /// `HarnessNotchWrapGeometry.resolve` for the notch: the header row rises into the bands beside
    /// the housing, the rest starts 5pt under its floor, the card grows by what the row adds.
    static func wrapped(classic: CGSize, headerHeight: CGFloat) -> Geometry {
        let slot = DroppyShellMetrics.shelfWidgetSlotInset
        let notchHeight = DroppyShellMetrics.physicalNotchHeight
        let edge = DroppyShellMetrics.shelfContentInsets(usesNotchStyle: true, notchHeight: notchHeight)
        let cardTop = edge.leading + slot - DroppyShellMetrics.expandedNotchTopRadius
        let shellWidth = max(classic.width + slot * 2 + edge.leading + edge.trailing,
                             DroppyShellMetrics.shelfMinimumWidth(usesNotchStyle: true))
        let band = DropletCutoutWrap.bandBesideCutout(surfaceWidth: shellWidth, cutoutWidth: notchWidth) - edge.leading - slot
        let row = max(headerHeight, (notchHeight + DropletCutoutWrap.clearanceUnderCutout - cardTop).rounded(.up))
        return Geometry(
            wrap: ShelfWidgetNotchWrap(headerHeight: row, bandWidth: band.rounded(.down)),
            card: CGSize(width: classic.width, height: classic.height + max(0, row - headerHeight)),
            insets: EdgeInsets(top: max(0, cardTop - slot) + slot, leading: edge.leading + slot,
                               bottom: edge.bottom + slot, trailing: edge.trailing + slot)
        )
    }
}

// MARK: - Shelf widget on the island

/// The widget alone on the island Droppy draws on an external or notchless display: a black
/// rounded shell with the island's corner radius and its uniform 14.5pt walls, no camera to clear.
private struct IslandShelfStill: View {
    let droplet: MxtuneDroplet

    var body: some View {
        let traits = droplet.widgetDescriptors[0].layoutTraits
        let card = CGSize(
            width: max(traits.preferredSoloWidth ?? 460, DroppyShellMetrics.shelfMinimumSoloCardWidth(usesNotchStyle: false)),
            height: traits.single?.initialContentHeight ?? DroppyShellMetrics.shelfWidgetStandardContentHeight
        )
        let context = ShelfWidgetContext(
            availableSize: card, isPaired: false, placement: .solo, isCompact: false,
            isShelfTransitioning: false, isPreview: false, surface: .dynamicIsland,
            usesIslandCurvature: true, usesAdaptiveForegrounds: false, notchWrap: nil
        )
        let slot = DroppyShellMetrics.shelfWidgetSlotInset
        let edge = DroppyShellMetrics.shelfContentInsets(usesNotchStyle: false)
        let shell = RoundedRectangle(cornerRadius: DroppyShellMetrics.expandedIslandCornerRadius, style: .continuous)

        DropletWidgetBox(layout: context.layout, contentInsets: context.contentInsets) {
            MxtuneWidget(droplet: droplet)
        }
        .environment(\.dropletWidgetIsVisible, true)
        .droppyAccent()
        .frame(width: card.width, height: card.height)
        .padding(EdgeInsets(top: edge.top + slot, leading: edge.leading + slot,
                            bottom: edge.bottom + slot, trailing: edge.trailing + slot))
        .environment(\.colorScheme, .dark)
        .background { shell.fill(Color.black) }
        .clipShape(shell)
        .fixedSize()
    }
}

/// Where the sketch drew a button, read back from the render.
@MainActor
final class AnchorBox {
    var rect: CGRect?
}

// MARK: - Droppy's Liquid menu

/// The rows of the menu a button on the sketch opens, drawn with the numbers of Droppy's Liquid
/// menu as DroppyKitHarness mirrors them (`DroppyLiquidMenuMetrics`, `DroppyLiquidMenuStyle.Ink`):
/// 36pt rows, a 20pt glyph slot, 13pt titles, the chosen row checked and highlighted the way the
/// menu opens on it. The glass under it is the compositor's, made from what is behind the menu.
struct LiquidMenuStill: View {
    let items: [DropletLiquidMenuItem]

    static let cornerRadius: CGFloat = 20
    private static let listInset: CGFloat = 6
    private static let rowHeight: CGFloat = 36
    private static let rowPadding: CGFloat = 8
    private static let spacing: CGFloat = 8
    private static let glyphSlot: CGFloat = 20
    private static let rowGap: CGFloat = 1
    private static let dividerBlock: CGFloat = 1 + 4 * 2
    private static let titleFont = NSFont.systemFont(ofSize: 13)

    /// `.auto()` width: the widest row, 200 to 300.
    private var width: CGFloat {
        let widest = items.map { ($0.title as NSString).size(withAttributes: [.font: Self.titleFont]).width }.max() ?? 0
        let row = Self.rowPadding * 2 + Self.glyphSlot + Self.spacing * 2 + widest + 16
        return min(max(ceil(row + Self.listInset * 2), 200), 300)
    }

    var size: CGSize {
        let dividers = items.dropFirst().filter(\.beginsGroup).count
        let height = Self.listInset * 2 + CGFloat(items.count) * Self.rowHeight
            + CGFloat(max(0, items.count - 1 - dividers)) * Self.rowGap + CGFloat(dividers) * Self.dividerBlock
        return CGSize(width: width, height: height)
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    if item.beginsGroup {
                        Rectangle().fill(Color.white.opacity(0.10))
                            .frame(height: 1)
                            .padding(.vertical, 4)
                            .padding(.horizontal, Self.rowPadding)
                    } else {
                        Color.clear.frame(height: Self.rowGap)
                    }
                }
                row(item)
            }
        }
        .padding(Self.listInset)
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func row(_ item: DropletLiquidMenuItem) -> some View {
        let chosen = item.isSelected && item.children == nil
        return HStack(spacing: Self.spacing) {
            Image(systemName: item.systemImage ?? "circle")
                .symbolVariant(.fill)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.70))
                .frame(width: Self.glyphSlot, height: Self.glyphSlot)
            Text(verbatim: item.title)
                .font(.system(size: 13))
                .foregroundStyle(Color.white)
                .lineLimit(1)
            Spacer(minLength: Self.spacing)
            if chosen {
                Image(systemName: "checkmark")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.70))
                    .frame(width: 16, alignment: .trailing)
            }
            if item.children != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.52))
                    .frame(width: 16, alignment: .trailing)
            }
        }
        .padding(.horizontal, Self.rowPadding)
        .frame(height: Self.rowHeight)
        .background {
            // The menu opens with its chosen row highlighted, as Droppy's keyboard selection.
            if chosen {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.10))
            }
        }
    }
}

extension View {
    /// Droppy's accent, the one it uses unless someone picked a system accent colour. Set here so
    /// the shots look the same on every Mac, whatever its accent setting.
    func droppyAccent() -> some View {
        let accent = Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 79 / 255, green: 86 / 255, blue: 255 / 255, alpha: 1)
                : NSColor(srgbRed: 18 / 255, green: 25 / 255, blue: 237 / 255, alpha: 1)
        })
        return tint(accent).accentColor(accent)
    }
}

struct ShotError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

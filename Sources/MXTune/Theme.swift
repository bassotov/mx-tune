import AppKit
import SwiftUI

/// Droppy-style palette and building blocks: soft grouped cards, one blue accent, pill buttons.
enum Theme {
    /// Droppy's action blue, sampled from its settings toggles.
    static let accent = Color(red: 0x18 / 255, green: 0x37 / 255, blue: 0xDF / 255)
    static let panel = dynamic(light: NSColor(srgbRed: 0.980, green: 0.980, blue: 0.996, alpha: 1),
                               dark: NSColor(srgbRed: 0.110, green: 0.110, blue: 0.122, alpha: 1))
    static let card = dynamic(light: NSColor(srgbRed: 0.957, green: 0.957, blue: 0.969, alpha: 1),
                              dark: NSColor(srgbRed: 0.173, green: 0.173, blue: 0.188, alpha: 1))
    static let hero = dynamic(light: NSColor(srgbRed: 0.935, green: 0.937, blue: 0.955, alpha: 1),
                              dark: NSColor(srgbRed: 0.145, green: 0.145, blue: 0.160, alpha: 1))

    static let cardRadius: CGFloat = 14
    static let rowHeight: CGFloat = 36

    private static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light })
    }
}

/// Section title outside a rounded card whose rows are split by inset hairlines.
struct CardSection<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)
            }
            _VariadicView.Tree(DividedRows()) { content }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }
}

private struct DividedRows: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(spacing: 0) {
            ForEach(children) { child in
                child
                if child.id != children.last?.id {
                    Divider().padding(.leading, 14)
                }
            }
        }
    }
}

/// One card row: label on the left, control on the right.
struct Row<Trailing: View>: View {
    let label: String
    @ViewBuilder let trailing: Trailing

    init(_ label: String, @ViewBuilder trailing: () -> Trailing) {
        self.label = label
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(label).lineLimit(1).fixedSize().layoutPriority(1)
            Spacer(minLength: 8)
            trailing
        }
        .font(.system(size: 13))
        .padding(.horizontal, 14)
        .frame(minHeight: Theme.rowHeight)
    }
}

/// Droppy's slider row: label · slider · value.
struct SliderRow: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    let commit: () -> Void

    var body: some View {
        Row(label) {
            // `Slider(value:in:step:)` draws tick marks on macOS, so snap to `step` in the binding instead.
            // `commit` fires only when the drag ends: every commit is a Bluetooth write to the mouse.
            Slider(value: snapped, in: range, label: { EmptyView() }, onEditingChanged: { editing in
                if !editing { commit() }
            })
            .tint(Theme.accent)
            .frame(minWidth: 80, maxWidth: 130)
            Text(format(value))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .trailing)
        }
    }

    private var snapped: Binding<Double> {
        Binding(
            get: { value },
            set: { raw in value = min(max((raw / step).rounded() * step, range.lowerBound), range.upperBound) }
        )
    }
}

/// Native switch in the one accent blue. Rows and the footer share `.small` so they read as one size.
struct SwitchRow: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Row(label) {
            Toggle(label, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Theme.accent)
                .controlSize(.small)
        }
    }
}

/// "value ⌃⌄" pop-up on a Liquid Glass capsule.
struct ValueMenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Text(text).lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 18, height: 18)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .glassEffect(.regular.interactive(), in: .capsule)
        .contentShape(.capsule)
    }
}

/// Small capsule button on Liquid Glass.
struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.primary.opacity(0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .glassEffect(.regular.interactive(), in: .capsule)
            .contentShape(.capsule)
    }
}

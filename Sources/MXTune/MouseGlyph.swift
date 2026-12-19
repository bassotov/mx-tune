import AppKit
import SwiftUI

/// The plain mouse mark: a stadium body and one wheel line, on Lucide's 24-point grid
/// (`rect x5 y2 w14 h20 rx7`, `M12 6v4`, stroke 2, round caps).
/// SF Symbols' `computermouse` splits the buttons with a cross, which reads as noise at menu bar size.
struct MouseGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        let o = CGPoint(x: rect.midX - 12 * s, y: rect.midY - 12 * s)
        var p = Path()
        p.addRoundedRect(in: CGRect(x: o.x + 5 * s, y: o.y + 2 * s, width: 14 * s, height: 20 * s),
                         cornerSize: CGSize(width: 7 * s, height: 7 * s), style: .circular)
        p.move(to: CGPoint(x: o.x + 12 * s, y: o.y + 6 * s))
        p.addLine(to: CGPoint(x: o.x + 12 * s, y: o.y + 10 * s))
        return p
    }

    /// The mark stroked at Lucide's weight for a given point size.
    static func stroked(size: CGFloat) -> some View {
        MouseGlyph()
            .stroke(style: StrokeStyle(lineWidth: size / 12, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }

    /// A template image for the menu bar, so it tints with the bar like a system symbol.
    static func menuBarImage(size: CGFloat = 18) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
            let path = NSBezierPath(cgPath: MouseGlyph().path(in: rect).cgPath)
            path.lineWidth = size / 12 * 0.9
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "MX Tune"
        return image
    }
}

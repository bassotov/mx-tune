import SwiftUI

/// MX Master 4 drawn as line art, traced from a side photo. Coordinates live in a
/// 2368 × 1568 design box; every remappable button is its own tappable shape.
enum SketchGeometry {
    static let box = CGSize(width: 2368, height: 1568)

    /// Silhouette, sampled from the photo's alpha edge.
    static let body = smooth([
        (18, 625), (25, 600), (79, 540), (144, 480), (212, 420), (277, 360), (355, 300), (434, 240),
        (527, 180), (676, 120), (922, 60), (1200, 20), (1320, 14), (1440, 18), (1635, 60), (1795, 120),
        (1902, 180), (1988, 240), (2059, 300), (2124, 360), (2180, 420), (2230, 480), (2275, 540),
        (2313, 600), (2339, 660), (2351, 720), (2348, 780), (2337, 840), (2315, 900), (2288, 960),
        (2254, 1020), (2210, 1080), (2160, 1140), (2102, 1200), (2037, 1260), (1963, 1320),
        (1886, 1380), (1804, 1440), (1711, 1500), (1600, 1540), (1520, 1544), (1440, 1526),
        (1360, 1493), (1280, 1452), (1200, 1401), (1120, 1350), (1040, 1301), (960, 1249),
        (918, 1200), (897, 1140), (888, 1080), (880, 1020), (868, 960), (850, 900), (800, 845),
        (720, 827), (640, 812), (560, 800), (480, 785), (400, 767), (320, 745), (240, 718),
        (160, 695), (80, 684), (39, 660),
    ], closed: true)

    // MARK: Shell form

    /// Lower edge of the left-button slab, running on as the top of the thumb-button shelf.
    static let slabEdge = smooth([(30, 622), (100, 675), (220, 700), (450, 692), (721, 679), (1000, 651)], closed: false)
    /// Where the slab's top surface rolls over into its front edge.
    static let slabRoll = smooth([(130, 630), (320, 619), (453, 605), (587, 584), (667, 560)], closed: false)
    /// Front edge of the textured shelf the thumb buttons sit in, dropping to the wing.
    static let shelfDrop = smooth([(721, 679), (714, 705), (728, 732), (754, 765), (776, 795), (822, 852)], closed: false)
    /// Seam between the button slab and the palm shell: down from the spine, then back along the
    /// top of the thumbwheel recess.
    static let deckSeam = smooth([
        (991, 51), (979, 90), (967, 150), (955, 210), (946, 270), (940, 330), (934, 390), (935, 422),
        (950, 443), (1002, 449),
    ], closed: false)
    /// Split between the two main buttons, from the wheel slot back to the seam.
    static let buttonSplit = smooth([(822, 194), (890, 180), (956, 165)], closed: false)

    /// Overhang under the left button: the one deep shadow on the mouse.
    static let underside: Path = {
        var p = Path()
        let pts: [(Double, Double)] = [
            (30, 622), (100, 675), (220, 700), (450, 692), (721, 679), (714, 705), (728, 732), (754, 765),
            (776, 795), (822, 852), (850, 910), (800, 850), (720, 832), (560, 805), (400, 772), (240, 722),
            (80, 688), (30, 660),
        ]
        p.addLines(pts.map { CGPoint(x: $0.0, y: $0.1) })
        p.closeSubpath()
        return p
    }()

    /// Cross-sections over the palm hump and the thumb wing.
    static let contours: [Path] = [
        smooth([(1690, 82), (1835, 300), (1925, 540), (1975, 780), (2030, 960)], closed: false),
        smooth([(1985, 245), (2110, 470), (2180, 700), (2170, 930), (2095, 1180)], closed: false),
    ]

    // MARK: Scroll wheel

    /// The window the wheel sits in. Only its front tip and the wedge behind the wheel show.
    static let wheelSlot = smooth([
        (458, 321), (484, 296), (560, 230), (700, 185), (765, 170), (810, 160), (850, 153), (840, 166),
        (822, 184), (806, 220),
        (782, 247), (744, 257), (657, 274), (588, 286), (519, 302),
    ], closed: true)
    /// Horizon of the tread, front to back.
    private static let wheelOuter: [(Double, Double)] = [
        (484, 302), (501, 267), (519, 236), (536, 208), (553, 187), (574, 170), (602, 158), (636, 152),
        (671, 150), (706, 153), (740, 161), (775, 172), (815, 187),
    ]
    /// Near edge of the tread, where it meets the polished side face.
    private static let wheelInner: [(Double, Double)] = [
        (498, 286), (529, 252), (564, 232), (610, 221), (661, 225), (727, 243), (768, 248),
    ]
    /// Groove that splits the tread in two.
    private static let wheelGroove: [(Double, Double)] = [
        (540, 214), (574, 187), (636, 173), (706, 179), (775, 194), (806, 203),
    ]
    /// The part of the wheel that stands above the slot. Tappable.
    static let wheel = smooth(wheelOuter + [(809, 202), (796, 222), (779, 241), (744, 252), (657, 269), (588, 281), (519, 297)], closed: true)
    static let wheelRim: Path = {
        var p = Path()
        p.addLines(samples(wheelInner, per: 8))
        p.addLines(samples(wheelGroove, per: 8))
        return p
    }()
    /// Ridges across the tread. They run along the axle, which points almost straight up here.
    static let wheelKnurl: Path = {
        var p = Path()
        let o = samples(wheelOuter, per: 6), i = samples(wheelInner, per: 8)
        for x in stride(from: 544.0, through: 760.0, by: 27.0) {
            guard let top = y(at: x, on: o), let bottom = y(at: x - 10, on: i) else { continue }
            p.move(to: CGPoint(x: x, y: top))
            p.addLine(to: CGPoint(x: x - 10, y: bottom))
        }
        return p
    }()

    // MARK: Top button

    static let modeShiftWell = rotatedRect(center: (1100, 148), size: (180, 66), radius: 20, angle: -7)
    static let modeShift = rotatedRect(center: (1100, 147), size: (160, 50), radius: 14, angle: -7)
    static let led = Path(ellipseIn: CGRect(x: -21, y: -7, width: 42, height: 14))
        .applying(place(center: (1257, 127), angle: -5))

    // MARK: Thumbwheel

    /// The thumbwheel is one cylinder on one axis, tilted with the button row below it. Everything
    /// here is drawn in the cylinder's own frame (x along the axle, y across it) and then placed.
    private static let thumbCenter = (1226.0, 535.0)
    /// Half the roller's length and its radius; the gap around it inside the recess.
    private static let rollerHalf = 216.0, rollerRadius = 91.0, thumbInset = 14.0
    /// The camera sits a little behind the mouse, so every ring around the cylinder (its two ends,
    /// the groove) bows toward the front by this much at mid-height.
    private static let ringBow = 8.0
    /// The cap: where it starts, where its dome begins to close, its tip, and its radius.
    private static let capStart = 226.0, capShoulder = 290.0, capTip = 411.0, capRadius = 84.0
    private static var thumbPlace: CGAffineTransform { place(center: thumbCenter, angle: rowAngle) }

    /// A ring around the cylinder at `x`, as seen from behind: top to bottom when `down`.
    private static func addRing(to p: inout Path, x: Double, radius: Double, down: Bool) {
        p.addQuadCurve(to: CGPoint(x: x, y: down ? radius : -radius), control: CGPoint(x: x - ringBow * 2, y: 0))
    }
    /// How far the ring at `x` has bowed forward at height `y`.
    private static func ring(_ x: Double, at y: Double) -> Double {
        x - ringBow * (1 - (y / rollerRadius) * (y / rollerRadius))
    }
    /// A bullet outline: straight sides from `start` to `shoulder`, then a dome closing at `tip`.
    private static func addDome(to p: inout Path, shoulder: Double, tip: Double, radius: Double) {
        let k = 0.5523, reach = tip - shoulder
        p.addLine(to: CGPoint(x: shoulder, y: -radius))
        p.addCurve(to: CGPoint(x: tip, y: 0), control1: CGPoint(x: shoulder + reach * k, y: -radius),
                   control2: CGPoint(x: tip, y: -radius * k))
        p.addCurve(to: CGPoint(x: shoulder, y: radius), control1: CGPoint(x: tip, y: radius * k),
                   control2: CGPoint(x: shoulder + reach * k, y: radius))
    }

    /// Recess the thumbwheel and its end cap sit in: the same gap all the way round.
    static let thumbWell: Path = {
        var p = Path()
        let left = -rollerHalf - thumbInset, r = rollerRadius + thumbInset, corner = 20.0
        p.move(to: CGPoint(x: left + corner, y: -r))
        addDome(to: &p, shoulder: capShoulder, tip: capTip + thumbInset + 6, radius: r)
        // The front wall bows with the roller's end, so the gap stays even there too.
        p.addLine(to: CGPoint(x: left + corner, y: r))
        p.addQuadCurve(to: CGPoint(x: left, y: r - corner), control: CGPoint(x: left, y: r))
        p.addQuadCurve(to: CGPoint(x: left, y: -r + corner), control: CGPoint(x: left - ringBow * 2, y: 0))
        p.addQuadCurve(to: CGPoint(x: left + corner, y: -r), control: CGPoint(x: left, y: -r))
        p.closeSubpath()
        return p.applying(thumbPlace)
    }()
    static let thumbWheel: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -rollerHalf, y: -rollerRadius))
        p.addLine(to: CGPoint(x: rollerHalf, y: -rollerRadius))
        addRing(to: &p, x: rollerHalf, radius: rollerRadius, down: true)
        p.addLine(to: CGPoint(x: -rollerHalf, y: rollerRadius))
        addRing(to: &p, x: -rollerHalf, radius: rollerRadius, down: false)
        p.closeSubpath()
        return p.applying(thumbPlace)
    }()
    /// Domed cap closing the back end of the roller. Its near edge is one more ring, so it nests
    /// against the roller's end.
    static let thumbCap: Path = {
        var p = Path()
        p.move(to: CGPoint(x: capStart, y: -capRadius))
        addDome(to: &p, shoulder: capShoulder, tip: capTip, radius: capRadius)
        p.addLine(to: CGPoint(x: capStart, y: capRadius))
        addRing(to: &p, x: capStart, radius: capRadius, down: false)
        p.closeSubpath()
        return p.applying(thumbPlace)
    }()
    /// Knurl lines run along the axle. Evenly spaced around the cylinder, they bunch toward its top
    /// and bottom edges as the surface turns away.
    static let thumbKnurl: Path = {
        var p = Path()
        // Polished groove between the two halves.
        let groove = (-17.0, 17.0)
        for deg in [-63.0, -45.5, -27.0, -9.0, 9.0, 27.0, 45.5, 63.0] {
            let y = rollerRadius * sin(deg * .pi / 180)
            p.move(to: CGPoint(x: ring(-rollerHalf, at: y) + 5, y: y))
            p.addLine(to: CGPoint(x: ring(groove.0, at: y), y: y))
            p.move(to: CGPoint(x: ring(groove.1, at: y), y: y))
            p.addLine(to: CGPoint(x: ring(rollerHalf, at: y) - 5, y: y))
        }
        for x in [groove.0, groove.1] {
            p.move(to: CGPoint(x: x, y: -rollerRadius))
            addRing(to: &p, x: x, radius: rollerRadius, down: true)
        }
        return p.applying(thumbPlace)
    }()

    // MARK: Thumb buttons

    /// The three thumb buttons sit on one line: it starts at the gesture button's centre and tilts
    /// with the shelf. Each is placed by where it starts and ends along that line.
    private static let rowOrigin = (891.0, 744.0), rowAngle = -5.0
    private static let rowHeight = 66.0, rowInset = 14.0
    private static func row(_ from: Double, _ to: Double, grow: Double = 0, radii: (Double, Double)) -> Path {
        let mid = (from + to) / 2, a = rowAngle * .pi / 180
        return rotatedRect(center: (rowOrigin.0 + mid * cos(a), rowOrigin.1 + mid * sin(a)),
                           size: (to - from + grow * 2, rowHeight + grow * 2),
                           radii: (radii.0 + grow, radii.1 + grow), angle: rowAngle)
    }
    private static let gestureSpan = (-110.0, 110.0), forwardSpan = (160.0, 377.0), backSpan = (399.0, 636.0)

    static let gesture = row(gestureSpan.0, gestureSpan.1, radii: (33, 33))
    /// Each side button is rounded at its outer end and square where the two meet.
    static let forward = row(forwardSpan.0, forwardSpan.1, radii: (30, 9))
    static let back = row(backSpan.0, backSpan.1, radii: (9, 30))
    /// The gesture button has a pocket of its own; the two side buttons share one. Both pockets
    /// keep the same margin around their buttons, so their edges line up.
    static let gestureWell = row(gestureSpan.0, gestureSpan.1, grow: rowInset, radii: (33, 33))
    static let buttonStrip = row(forwardSpan.0, backSpan.1, grow: rowInset, radii: (30, 30))

    // MARK: Haptic panel

    private static let hapticPoints: [(Double, Double)] = [
        (904, 840), (915, 817), (948, 806), (1020, 799), (1102, 791), (1354, 766), (1522, 749), (1606, 741), (1690, 745),
        (1749, 762), (1816, 804), (1900, 863), (1984, 926), (2026, 964), (2047, 997), (2053, 1039),
        (2043, 1081), (2010, 1132), (1942, 1190), (1858, 1266), (1774, 1342), (1690, 1405), (1648, 1430),
        (1589, 1444), (1522, 1444), (1455, 1430), (1354, 1384), (1270, 1333), (1186, 1283), (1102, 1232),
        (1052, 1199), (1010, 1161), (989, 1123), (968, 1056), (951, 989), (930, 922), (912, 874),
    ]
    static let hapticPad = smooth(hapticPoints, closed: true)
    /// Inner edge of the panel's bevel.
    static let hapticBevel: Path = {
        let c = (1470.0, 1090.0), k = 0.955
        return smooth(hapticPoints.map { (c.0 + ($0.0 - c.0) * k, c.1 + ($0.1 - c.1) * k) }, closed: true)
    }()

    static func path(for control: Control) -> Path? {
        switch control {
        case .middle: return wheel
        case .modeShift: return modeShift
        case .gesture: return gesture
        case .forward: return forward
        case .back: return back
        case .hapticPanel: return hapticPad
        }
    }

    // MARK: Path helpers

    /// Catmull-Rom spline through the points, as cubic Béziers.
    static func smooth(_ pts: [(Double, Double)], closed: Bool) -> Path {
        let p = pts.map { CGPoint(x: $0.0, y: $0.1) }
        var path = Path()
        guard p.count > 2 else { return path }
        let n = p.count
        func at(_ i: Int) -> CGPoint {
            closed ? p[(i + n) % n] : p[min(max(i, 0), n - 1)]
        }
        path.move(to: p[0])
        for i in 0..<(closed ? n : n - 1) {
            let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        if closed { path.closeSubpath() }
        return path
    }

    /// Points along the open Catmull-Rom spline through `pts`, `per` per segment.
    static func samples(_ pts: [(Double, Double)], per: Int) -> [CGPoint] {
        let p = pts.map { CGPoint(x: $0.0, y: $0.1) }
        let n = p.count
        func at(_ i: Int) -> CGPoint { p[min(max(i, 0), n - 1)] }
        var out: [CGPoint] = []
        for i in 0..<(n - 1) {
            let p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2)
            for k in 0..<per {
                let t = Double(k) / Double(per), t2 = t * t, t3 = t2 * t
                func f(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
                    0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3)
                }
                out.append(CGPoint(x: f(p0.x, p1.x, p2.x, p3.x), y: f(p0.y, p1.y, p2.y, p3.y)))
            }
        }
        out.append(p[n - 1])
        return out
    }

    /// Parallel diagonal strokes covering `rect`, for shading a clipped region.
    static func hatch(_ rect: CGRect, spacing: Double) -> Path {
        var p = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            p.move(to: CGPoint(x: x, y: rect.maxY))
            p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += spacing
        }
        return p
    }

    /// Height of a left-to-right polyline at `x`, or nil outside its span.
    static func y(at x: Double, on line: [CGPoint]) -> Double? {
        for (a, b) in zip(line, line.dropFirst()) where a.x <= x && x <= b.x && b.x > a.x {
            return a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
        }
        return nil
    }

    /// Closed polygon with every corner rounded to `radius`.
    static func polygon(_ pts: [(Double, Double)], radius: Double) -> Path {
        let p = pts.map { CGPoint(x: $0.0, y: $0.1) }
        var path = Path()
        guard let first = p.first, let last = p.last else { return path }
        path.move(to: CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2))
        for i in p.indices {
            path.addArc(tangent1End: p[i], tangent2End: p[(i + 1) % p.count], radius: radius)
        }
        path.closeSubpath()
        return path
    }

    static func place(center: (Double, Double), angle: Double) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: angle * .pi / 180)
            .concatenating(CGAffineTransform(translationX: center.0, y: center.1))
    }

    static func rotatedRect(center: (Double, Double), size: (Double, Double), radius: Double, angle: Double) -> Path {
        let rect = CGRect(x: -size.0 / 2, y: -size.1 / 2, width: size.0, height: size.1)
        return Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
            .applying(place(center: center, angle: angle))
    }

    /// A rounded rectangle whose leading and trailing ends take different radii.
    static func rotatedRect(center: (Double, Double), size: (Double, Double), radii: (Double, Double), angle: Double) -> Path {
        let rect = CGRect(x: -size.0 / 2, y: -size.1 / 2, width: size.0, height: size.1)
        let corners = RectangleCornerRadii(topLeading: radii.0, bottomLeading: radii.0, bottomTrailing: radii.1, topTrailing: radii.1)
        return Path(roundedRect: rect, cornerRadii: corners, style: .continuous)
            .applying(place(center: center, angle: angle))
    }
}

/// The sketch, scaled to fit, with interactive buttons.
///
/// Each button is its own view, framed to its shape's bounds, so a host can turn it into a control
/// of its own (`controlButton`: the droplet makes each one a Liquid menu button that opens on the
/// spot). Without one, a tap selects the button.
struct MouseSketch: View {
    let controls: [Control]
    @Binding var selected: Control?
    let pressed: Control?
    var accent: Color = Theme.accent
    var controlButton: ((Control, AnyView) -> AnyView)? = nil
    @State private var hovered: Control?

    private let ink = Color.primary

    init(controls: [Control], selected: Binding<Control?>, pressed: Control?, accent: Color = Theme.accent,
         controlButton: ((Control, AnyView) -> AnyView)? = nil) {
        self.controls = controls
        self._selected = selected
        self.pressed = pressed
        self.accent = accent
        self.controlButton = controlButton
    }

    /// For a screen that always has one button selected.
    init(controls: [Control], selected: Binding<Control>, pressed: Control?, accent: Color = Theme.accent) {
        self.init(controls: controls,
                  selected: Binding<Control?>(get: { selected.wrappedValue }, set: { if let c = $0 { selected.wrappedValue = c } }),
                  pressed: pressed, accent: accent)
    }

    var body: some View {
        GeometryReader { g in
            let box = SketchGeometry.box
            let s = min(g.size.width / box.width, g.size.height / box.height)
            let t = CGAffineTransform(scaleX: s, y: s)
                .concatenating(CGAffineTransform(translationX: (g.size.width - box.width * s) / 2,
                                                 y: (g.size.height - box.height * s) / 2))
            ZStack(alignment: .topLeading) {
                MouseLineArt(t: t)
                // Biggest first, so the small buttons sit on top of the haptic panel they border.
                ForEach(stacked) { control in
                    if let path = SketchGeometry.path(for: control)?.applying(t) {
                        controlView(control, path)
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
    }

    private var stacked: [Control] {
        controls.sorted {
            let a = SketchGeometry.path(for: $0)?.boundingRect, b = SketchGeometry.path(for: $1)?.boundingRect
            return (a?.width ?? 0) * (a?.height ?? 0) > (b?.width ?? 0) * (b?.height ?? 0)
        }
    }

    /// The button's shape in a frame of its own bounds, placed where it sits on the mouse.
    private func controlView(_ control: Control, _ path: Path) -> some View {
        let bounds = path.boundingRect.insetBy(dx: -2, dy: -2)
        let local = path.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        let face = controlFace(control, local)
            .frame(width: bounds.width, height: bounds.height)
            .contentShape(local)
            .onHover { hovered = $0 ? control : (hovered == control ? nil : hovered) }
            .help(control.title)
            .accessibilityElement()
            .accessibilityLabel(Text(control.title))
            .accessibilityAddTraits(.isButton)
            .anchorPreference(key: SketchControlBounds.self, value: .bounds) { [control: $0] }
        let wrapped: AnyView = controlButton?(control, AnyView(face))
            ?? AnyView(face.onTapGesture { selected = control })
        return wrapped.position(x: bounds.midX, y: bounds.midY)
    }

    private func controlFace(_ control: Control, _ path: Path) -> some View {
        let isSelected = control == selected
        let isPressed = control == pressed
        let isHovered = control == hovered
        return ZStack {
            path.fill(accent.opacity(isPressed ? 0.45 : isSelected ? 0.22 : isHovered ? 0.1 : 0))
            path.stroke(isSelected || isHovered ? accent : ink.opacity(0.7),
                        lineWidth: isSelected ? 2 : 1.2)
        }
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .animation(.easeOut(duration: 0.3), value: isPressed)
        .animation(.easeOut(duration: 0.1), value: isHovered)
    }
}

/// Where each button sits, for a view that points at one (the screenshot tool anchors a menu there).
struct SketchControlBounds: PreferenceKey {
    static let defaultValue: [Control: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Control: Anchor<CGRect>], nextValue: () -> [Control: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Everything that is not a button: silhouette, recesses, wheels, form lines and light tone.
/// Monochrome; raised parts are paper-coloured, recesses carry a faint wash of ink.
private struct MouseLineArt: View {
    let t: CGAffineTransform

    private typealias G = SketchGeometry
    private let ink = Color.primary
    /// Fills are skipped while tracing so the reference photo stays visible.
    private static let tracing = ProcessInfo.processInfo.environment["MXTUNE_TRACE"] != nil
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }
    /// Raised parts catch the light in both appearances.
    private var paper: Color { Self.tracing ? .clear : dark ? Color(white: 0.23) : Theme.panel }
    private var shellFill: Color { Self.tracing ? .clear : dark ? Color.white.opacity(0.045) : Theme.panel.opacity(0.6) }
    /// Shadow tone. Always darkens, so recesses stay recesses on a dark card.
    private func wash(_ opacity: Double) -> Color {
        Self.tracing ? .clear : Color.black.opacity(dark ? min(opacity * 3, 1) : opacity)
    }
    private func hair(_ path: Path, _ opacity: Double, _ width: CGFloat = 0.8) -> some View {
        path.applying(t)
            .stroke(ink.opacity(opacity), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    var body: some View {
        ZStack {
            shell
            scrollWheel
            topButton
            thumbWheel
            thumbButtons
            // Haptic panel: a darker material, with its bevel.
            G.hapticPad.applying(t).fill(wash(0.1))
            hair(G.hapticBevel, 0.22, 0.7)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var shell: some View {
        let outline = G.body.applying(t)
        outline.fill(shellFill)
        // The form turns away from the light toward the base.
        outline.fill(LinearGradient(colors: [wash(0), wash(0.07)], startPoint: .top, endPoint: .bottom))
        G.underside.applying(t).fill(wash(0.08)).clipShape(outline)
        G.hatch(G.underside.boundingRect, spacing: 30).applying(t)
            .stroke(ink.opacity(0.16), lineWidth: 0.6)
            .clipShape(G.underside.applying(t))
            .clipShape(outline)
        ForEach(Array(G.contours.enumerated()), id: \.offset) { _, c in hair(c, 0.16, 0.7) }
        hair(G.slabRoll, 0.2, 0.7)
        hair(G.deckSeam, 0.5, 0.9)
        hair(G.buttonSplit, 0.3, 0.7)
        hair(G.slabEdge, 0.5, 0.9)
        hair(G.shelfDrop, 0.4, 0.9)
        outline.stroke(ink.opacity(0.78), style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
    }

    @ViewBuilder private var scrollWheel: some View {
        G.wheelSlot.applying(t).fill(wash(0.12))
        hair(G.wheelSlot, 0.5, 0.9)
        G.wheel.applying(t).fill(paper)
        hair(G.wheelKnurl, 0.4, 0.6)
        hair(G.wheelRim, 0.5, 0.7)
    }

    @ViewBuilder private var topButton: some View {
        G.modeShiftWell.applying(t).fill(wash(0.1))
        hair(G.modeShiftWell, 0.35, 0.7)
        G.modeShift.applying(t).fill(paper)
        G.led.applying(t).fill(ink.opacity(0.5))
    }

    @ViewBuilder private var thumbWheel: some View {
        G.thumbWell.applying(t).fill(wash(0.1))
        hair(G.thumbWell, 0.45, 0.9)
        G.thumbWheel.applying(t).fill(paper)
        hair(G.thumbKnurl, 0.34, 0.6)
        hair(G.thumbWheel, 0.7, 1.1)
        G.thumbCap.applying(t).fill(paper)
        hair(G.thumbCap, 0.6, 1)
    }

    @ViewBuilder private var thumbButtons: some View {
        G.gestureWell.applying(t).fill(wash(0.1))
        hair(G.gestureWell, 0.35, 0.7)
        G.buttonStrip.applying(t).fill(wash(0.1))
        hair(G.buttonStrip, 0.35, 0.7)
        G.gesture.applying(t).fill(paper)
        G.forward.applying(t).fill(paper)
        G.back.applying(t).fill(paper)
    }
}

/// Faint dot grid behind the sketch — the "drawing board".
struct DotGrid: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 12
            var y: CGFloat = step / 2
            while y < size.height {
                var x: CGFloat = step / 2
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.7, y: y - 0.7, width: 1.4, height: 1.4)),
                             with: .color(.primary.opacity(0.09)))
                    x += step
                }
                y += step
            }
        }
    }
}

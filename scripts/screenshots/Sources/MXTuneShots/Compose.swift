import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// MARK: - Spec (scenes.json)

struct Spec: Decodable {
    struct Canvas: Decodable { var width: Int; var height: Int }
    struct Style {
        var titleSize: CGFloat = 108
        var subtitleSize: CGFloat = 46
        var margin: CGFloat = 170
        var platePadding: CGFloat = 34
        var plateTint: Double = 0.10
        var plateBlur: Double = 36
        var scrim: Double = 0.75
    }
    struct Scene: Decodable {
        /// Output name under docs/screenshots, e.g. "01-buttons.png".
        var file: String
        var title: String
        var subtitle: String?
        /// A key of `backgrounds`.
        var background: String
        /// Which part of the wallpaper survives the crop to the canvas, 0 = left edge, 1 = right edge.
        var backgroundFocus: Double?
        /// The same vertically, 0 = top, 1 = bottom. A band keeps a strip of a 16:10 wallpaper.
        var backgroundFocusY: Double?
        /// This scene's own canvas, in pixels; the spec's otherwise. The Store's bands are wide.
        var canvas: Canvas?
        /// For `band-panes`: settings sections to show side by side, each `[first, last]`.
        var crops: [[Int]]?
        /// false: the Store gets it but the README does not, so it is not written to docs/.
        var docs: Bool?
        /// A raw capture name: settings-pane, shelf-notch or menubar-panel.
        var capture: String
        /// For the settings pane: the first and last section to show, counted from 0 down the page.
        var sections: [Int]?
        /// left, right, top, notch, band (the shelf flush with the top of a wide wallpaper band, no
        /// words) or band-panes (settings sections side by side on a band, no words).
        var layout: String
        /// The largest size to show the UI at, in canvas pixels per UI point (2 = life size on a 2560-wide Retina canvas).
        var zoom: CGFloat?
        /// Corner radius of the UI, in UI points. 0 for none.
        var corner: CGFloat?
        /// Whether to put a blurred glass plate behind the UI.
        var plate: Bool?
        /// Whether the Store gets this one (in order, up to eight).
        var store: Bool?
        /// Per-scene overrides of the style's type size and, for left/right, the text column's width.
        var titleSize: CGFloat?
        var textWidth: CGFloat?
    }

    var canvas: Canvas
    var style: Style?
    /// Name → URL. render.sh downloads each into the backgrounds cache as <name>.png.
    var backgrounds: [String: String]
    /// The Store copies are named with this, {n} counting from 1.
    var storeAssetName: String
    var scenes: [Scene]
}

extension Spec.Style: Decodable {
    private enum Keys: String, CodingKey { case titleSize, subtitleSize, margin, platePadding, plateTint, plateBlur, scrim }

    /// Every key is optional: a spec names only what it changes.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: Keys.self)
        titleSize = try c.decodeIfPresent(CGFloat.self, forKey: .titleSize) ?? titleSize
        subtitleSize = try c.decodeIfPresent(CGFloat.self, forKey: .subtitleSize) ?? subtitleSize
        margin = try c.decodeIfPresent(CGFloat.self, forKey: .margin) ?? margin
        platePadding = try c.decodeIfPresent(CGFloat.self, forKey: .platePadding) ?? platePadding
        plateTint = try c.decodeIfPresent(Double.self, forKey: .plateTint) ?? plateTint
        plateBlur = try c.decodeIfPresent(Double.self, forKey: .plateBlur) ?? plateBlur
        scrim = try c.decodeIfPresent(Double.self, forKey: .scrim) ?? scrim
    }
}

// MARK: - Compose

@MainActor
enum Compose {
    static func run(spec specURL: URL, raw: URL, backgrounds: URL, out: URL, storeAssets: URL?, manifest: URL?) throws {
        let spec = try JSONDecoder().decode(Spec.self, from: Data(contentsOf: specURL))
        let style = spec.style ?? Spec.Style()
        let meta = try JSONDecoder().decode(RawMeta.self, from: Data(contentsOf: raw.appendingPathComponent("captures.json")))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        var storeFiles: [URL] = []
        // Store-only scenes: rendered next to the raw captures, then copied into the droplet's Assets.
        let storeOnly = raw.deletingLastPathComponent().appendingPathComponent("store")
        try FileManager.default.createDirectory(at: storeOnly, withIntermediateDirectories: true)
        for scene in spec.scenes {
            let image = try render(scene, spec: spec, style: style, raw: raw, meta: meta, backgrounds: backgrounds)
            let url = (scene.docs ?? true ? out : storeOnly).appendingPathComponent(scene.file)
            try writePNG(image, to: url)
            print("  \(url.lastPathComponent)")
            if scene.store == true { storeFiles.append(url) }
        }

        guard let storeAssets, let manifest else { return }
        guard storeFiles.count <= 8 else { throw ShotError("the Store takes at most eight screenshots; \(storeFiles.count) scenes say store") }
        var names: [String] = []
        for (index, file) in storeFiles.enumerated() {
            let name = spec.storeAssetName.replacingOccurrences(of: "{n}", with: "\(index + 1)")
            let target = storeAssets.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: file, to: target)
            names.append(name)
        }
        // Earlier runs may have written more of them.
        for n in (storeFiles.count + 1)...(storeFiles.count + 8) {
            let stale = storeAssets.appendingPathComponent(spec.storeAssetName.replacingOccurrences(of: "{n}", with: "\(n)"))
            try? FileManager.default.removeItem(at: stale)
        }
        try setScreenshots(names, in: manifest)
        print("  Store: \(names.joined(separator: ", ")) in \(storeAssets.lastPathComponent)/, listed in \(manifest.lastPathComponent)")
    }

    /// Rewrites only the `"screenshots": [...]` value, leaving the rest of the file as it was written.
    private static func setScreenshots(_ names: [String], in manifest: URL) throws {
        let text = try String(contentsOf: manifest, encoding: .utf8)
        let list = names.isEmpty ? "[]" : "[\n" + names.map { "    \"\($0)\"" }.joined(separator: ",\n") + "\n  ]"
        let pattern = try NSRegularExpression(pattern: #""screenshots"\s*:\s*\[[^\]]*\]"#)
        let range = NSRange(text.startIndex..., in: text)
        guard pattern.firstMatch(in: text, range: range) != nil else {
            throw ShotError("\(manifest.lastPathComponent) has no \"screenshots\" key to fill in")
        }
        let updated = pattern.stringByReplacingMatches(in: text, range: range,
                                                       withTemplate: NSRegularExpression.escapedTemplate(for: "\"screenshots\": \(list)"))
        if updated != text { try updated.write(to: manifest, atomically: true, encoding: .utf8) }
        // A sanity check that the result is still JSON.
        _ = try JSONSerialization.jsonObject(with: Data(updated.utf8))
    }

    // MARK: Scene

    private static func render(_ scene: Spec.Scene, spec: Spec, style: Spec.Style, raw: URL, meta: RawMeta, backgrounds: URL) throws -> CGImage {
        let rawScale = meta.scale
        let size = scene.canvas ?? spec.canvas
        let W = CGFloat(size.width), H = CGFloat(size.height)
        let canvas = try Canvas(width: size.width, height: size.height)

        // Wallpaper, aspect-filled.
        let wallURL = backgrounds.appendingPathComponent("\(scene.background).png")
        guard let wall = loadImage(wallURL) else { throw ShotError("missing background \(wallURL.path); run render.sh to download it") }
        let wallpaper = aspectFill(wall, width: W, height: H, focus: scene.backgroundFocus ?? 0.5, focusY: scene.backgroundFocusY ?? 0.5)
        canvas.ctx.draw(wallpaper, in: CGRect(x: 0, y: 0, width: W, height: H))

        // The UI capture, cropped to the scene's sections.
        let rawURL = raw.appendingPathComponent("\(scene.capture).png")
        guard var ui = loadImage(rawURL) else { throw ShotError("missing raw capture \(rawURL.path)") }
        switch scene.layout {
        case "band":
            return try band(scene, canvas: canvas, ui: ui, raw: raw, meta: meta)
        case "island":
            return try island(scene, canvas: canvas, ui: ui, meta: meta)
        case "band-panes":
            return try bandPanes(scene, style: style, canvas: canvas, ui: ui, wallpaper: wallpaper, rawScale: rawScale)
        default:
            break
        }
        if let sections = scene.sections {
            ui = try crop(ui, sections: sections, rawScale: rawScale)
        }

        let margin = style.margin
        let title = Typeset.title(scene.title, size: scene.titleSize ?? style.titleSize)
        let subtitle = scene.subtitle.map { Typeset.subtitle($0, size: style.subtitleSize) }
        let maxScale = min(1, (scene.zoom ?? 3) / rawScale) // never upscale the capture's pixels

        var uiRect: CGRect      // top-left origin, canvas pixels
        var textRect: CGRect
        var alignment: NSTextAlignment = .left
        switch scene.layout {
        case "left", "right":
            let textWidth: CGFloat = scene.textWidth ?? 800
            let gap: CGFloat = 120
            let box = CGSize(width: W - margin * 2 - textWidth - gap, height: H - margin * 1.2)
            let s = min(box.width / CGFloat(ui.width), box.height / CGFloat(ui.height), maxScale)
            let size = CGSize(width: CGFloat(ui.width) * s, height: CGFloat(ui.height) * s)
            // The pair is centred as a group, so a narrow UI does not leave a hole.
            let groupWidth = textWidth + gap + size.width
            let x0 = (W - groupWidth) / 2
            let textBlock = Typeset.measure(title, subtitle, width: textWidth)
            if scene.layout == "left" {
                textRect = CGRect(x: x0, y: (H - textBlock.height) / 2, width: textWidth, height: textBlock.height)
                uiRect = CGRect(x: x0 + textWidth + gap, y: (H - size.height) / 2, width: size.width, height: size.height)
            } else {
                uiRect = CGRect(x: x0, y: (H - size.height) / 2, width: size.width, height: size.height)
                textRect = CGRect(x: x0 + size.width + gap, y: (H - textBlock.height) / 2, width: textWidth, height: textBlock.height)
            }
        case "top":
            alignment = .center
            let textWidth = W - margin * 2
            let textBlock = Typeset.measure(title, subtitle, width: textWidth, alignment: .center)
            textRect = CGRect(x: margin, y: margin * 0.8, width: textWidth, height: textBlock.height)
            let top = textRect.maxY + 90
            let box = CGSize(width: W - margin * 2, height: H - top - margin * 0.6)
            let s = min(box.width / CGFloat(ui.width), box.height / CGFloat(ui.height), maxScale)
            let size = CGSize(width: CGFloat(ui.width) * s, height: CGFloat(ui.height) * s)
            uiRect = CGRect(x: (W - size.width) / 2, y: top + (box.height - size.height) / 2, width: size.width, height: size.height)
        case "notch":
            // Flush with the top edge, like the real notch.
            alignment = .center
            let box = CGSize(width: W * 0.72, height: H * 0.5)
            let s = min(box.width / CGFloat(ui.width), box.height / CGFloat(ui.height), maxScale)
            let size = CGSize(width: CGFloat(ui.width) * s, height: CGFloat(ui.height) * s)
            uiRect = CGRect(x: (W - size.width) / 2, y: 0, width: size.width, height: size.height)
            let textWidth = W - margin * 2
            let textBlock = Typeset.measure(title, subtitle, width: textWidth, alignment: .center)
            let free = (uiRect.maxY, H - margin * 0.6)
            // A little above the middle of what is left: wallpapers keep their art low.
            textRect = CGRect(x: margin, y: free.0 + (free.1 - free.0 - textBlock.height) * 0.38, width: textWidth, height: textBlock.height)
        default:
            throw ShotError("\(scene.file): unknown layout \(scene.layout)")
        }

        let pixelsPerPoint = uiRect.width / (CGFloat(ui.width) / rawScale)
        let corner = (scene.corner ?? 18) * pixelsPerPoint

        // A soft ultramarine glow behind the words calms whatever art sits there.
        if style.scrim > 0 { canvas.scrim(around: textRect, opacity: style.scrim) }

        if scene.plate ?? true {
            let pad = style.platePadding
            let plate = uiRect.insetBy(dx: -pad, dy: -pad)
            canvas.glassPlate(plate, radius: corner + pad, wallpaper: wallpaper, blur: style.plateBlur, tint: style.plateTint)
        }
        canvas.draw(ui, in: uiRect, radius: corner)
        canvas.text(title, subtitle, in: textRect, alignment: alignment)
        return try canvas.image()
    }

    // MARK: Bands

    /// The Store's lead format: the shelf at the top centre of a wide wallpaper band, flush with
    /// its top edge like the real notch, and nothing else. An overlay the capture carries (an open
    /// Liquid menu) is laid on glass made from what is behind it. `zoom` is the largest size; the
    /// shelf and its overlay are scaled down together until they fit above the band's foot.
    private static func band(_ scene: Spec.Scene, canvas: Canvas, ui: CGImage, raw: URL, meta: RawMeta) throws -> CGImage {
        let W = canvas.width, H = canvas.height
        let size = CGSize(width: CGFloat(ui.width) / meta.scale, height: CGFloat(ui.height) / meta.scale)
        let overlay = meta.overlays?[scene.capture]
        var extent = CGRect(origin: .zero, size: size)
        if let o = overlay { extent = extent.union(CGRect(x: o.x, y: o.y, width: o.width, height: o.height)) }
        let foot = H * 0.07
        let k = min(scene.zoom ?? 2, (H - foot) / extent.height, (W * 0.9) / extent.width)
        let origin = CGPoint(x: (W - size.width * k) / 2, y: 0)
        canvas.draw(ui, in: CGRect(x: origin.x, y: origin.y, width: size.width * k, height: size.height * k), radius: 0)
        if let o = overlay {
            let url = raw.appendingPathComponent("\(o.image).png")
            guard let image = loadImage(url) else { throw ShotError("missing raw capture \(url.path)") }
            let rect = CGRect(x: origin.x + o.x * k, y: origin.y + o.y * k, width: o.width * k, height: o.height * k)
            canvas.liquidGlass(rect, radius: o.radius * k)
            canvas.draw(image, in: rect, radius: o.radius * k)
        }
        return try canvas.image()
    }

    /// The island as Droppy floats it on an external display: centred on the wallpaper, as large
    /// as `zoom` allows inside a margin, nothing else. The Store's card format.
    private static func island(_ scene: Spec.Scene, canvas: Canvas, ui: CGImage, meta: RawMeta) throws -> CGImage {
        let W = canvas.width, H = canvas.height
        let size = CGSize(width: CGFloat(ui.width) / meta.scale, height: CGFloat(ui.height) / meta.scale)
        let k = min(scene.zoom ?? 2, (W * 0.88) / size.width, (H * 0.8) / size.height)
        let rect = CGRect(x: (W - size.width * k) / 2, y: (H - size.height * k) / 2,
                          width: size.width * k, height: size.height * k)
        canvas.draw(ui, in: rect, radius: 0)
        return try canvas.image()
    }

    /// Settings sections side by side on a band, each on its own frosted plate, no words.
    private static func bandPanes(_ scene: Spec.Scene, style: Spec.Style, canvas: Canvas, ui: CGImage, wallpaper: CGImage, rawScale: CGFloat) throws -> CGImage {
        let W = canvas.width, H = canvas.height
        let crops = try (scene.crops ?? [[0, 0]]).map { try crop(ui, sections: $0, rawScale: rawScale) }
        let gap = W * 0.025, margin = H * 0.12
        let widths = crops.map { CGFloat($0.width) }, heights = crops.map { CGFloat($0.height) }
        let maxScale = min(1, (scene.zoom ?? 3) / rawScale)
        let s = min(maxScale,
                    (W - margin * 2 - gap * CGFloat(crops.count - 1)) / widths.reduce(0, +),
                    (H - margin * 2) / (heights.max() ?? 1))
        let total = widths.reduce(0, +) * s + gap * CGFloat(crops.count - 1)
        var x = (W - total) / 2
        let top = (H - (heights.max() ?? 0) * s) / 2 // one top line, like settings cards side by side
        let corner = (scene.corner ?? 18) * s * rawScale
        for (image, (w, h)) in zip(crops, zip(widths, heights)) {
            let rect = CGRect(x: x, y: top, width: w * s, height: h * s)
            if scene.plate ?? true {
                let pad = style.platePadding * s * rawScale / 2
                canvas.glassPlate(rect.insetBy(dx: -pad, dy: -pad), radius: corner + pad, wallpaper: wallpaper,
                                  blur: style.plateBlur, tint: style.plateTint)
            }
            canvas.draw(image, in: rect, radius: corner)
            x += w * s + gap
        }
        return try canvas.image()
    }

    // MARK: Sections

    /// Finds the pane's sections (blocks of content separated by tall runs of plain background)
    /// and crops to sections[0]...sections[1], with some of the surrounding background kept.
    private static func crop(_ image: CGImage, sections: [Int], rawScale: CGFloat) throws -> CGImage {
        let blocks = try contentBlocks(image, minGap: Int(20 * rawScale))
        guard let first = sections.first, let last = sections.last, first >= 0, first <= last, last < blocks.count else {
            throw ShotError("sections \(sections) out of range: the pane has \(blocks.count) (\(blocks))")
        }
        let pad = Int(22 * rawScale)
        let top = max(0, blocks[first].lowerBound - pad)
        let bottom = min(image.height, blocks[last].upperBound + pad)
        guard let cropped = image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: bottom - top)) else {
            throw ShotError("could not crop the pane")
        }
        return cropped
    }

    /// Row ranges (top-down) that hold anything but the background colour.
    private static func contentBlocks(_ image: CGImage, minGap: Int) throws -> [Range<Int>] {
        let bitmap = try Bitmap(image)
        let bg = bitmap.pixel(x: 1, y: bitmap.height - 2)
        var blank = [Bool](repeating: true, count: bitmap.height)
        for y in 0..<bitmap.height {
            var x = 0
            while x < bitmap.width {
                let p = bitmap.pixel(x: x, y: y)
                if abs(Int(p.0) - Int(bg.0)) > 6 || abs(Int(p.1) - Int(bg.1)) > 6 || abs(Int(p.2) - Int(bg.2)) > 6 {
                    blank[y] = false
                    break
                }
                x += 3
            }
        }
        var blocks: [Range<Int>] = []
        var start: Int?
        var lastInk = -1
        for y in 0..<bitmap.height where !blank[y] {
            if let s = start, y - lastInk > minGap {
                blocks.append(s..<(lastInk + 1))
                start = y
            } else if start == nil {
                start = y
            }
            lastInk = y
        }
        if let s = start { blocks.append(s..<(lastInk + 1)) }
        return blocks
    }

    // MARK: Images

    static func loadImage(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func aspectFill(_ image: CGImage, width: CGFloat, height: CGFloat, focus: Double, focusY: Double) -> CGImage {
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let s = max(width / iw, height / ih)
        let cropW = width / s, cropH = height / s
        let x = (iw - cropW) * CGFloat(min(max(focus, 0), 1))
        let y = (ih - cropH) * CGFloat(min(max(focusY, 0), 1)) // CGImage rows run top-down
        let cropped = image.cropping(to: CGRect(x: x, y: y, width: cropW, height: cropH).integral) ?? image
        // Resample once, with high quality, to the canvas size.
        let ctx = CGContext(data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ShotError("cannot write \(url.path)")
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw ShotError("cannot write \(url.path)") }
    }
}

struct RawMeta: Codable {
    var scale: CGFloat
    /// Capture name → a second image drawn over it on glass, in the capture's points.
    var overlays: [String: Overlay]?

    struct Overlay: Codable {
        var image: String
        var x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
        var radius: CGFloat
    }
}

// MARK: - Canvas

/// A CoreGraphics canvas with a top-left origin.
private final class Canvas {
    let ctx: CGContext
    let width: CGFloat, height: CGFloat
    private let ci = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])

    init(width: Int, height: Int) throws {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw ShotError("cannot make a \(width)×\(height) canvas")
        }
        ctx.interpolationQuality = .high
        self.ctx = ctx
        self.width = CGFloat(width)
        self.height = CGFloat(height)
    }

    /// Top-left rect → CoreGraphics rect.
    private func cg(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height) }

    func draw(_ image: CGImage, in rect: CGRect, radius: CGFloat) {
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: cg(rect), cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.draw(image, in: cg(rect))
        ctx.restoreGState()
    }

    func scrim(around rect: CGRect, opacity: Double) {
        let center = CGPoint(x: rect.midX, y: height - rect.midY)
        let radius = max(rect.width, rect.height) * 0.75
        let ultramarine = CGColor(srgbRed: 18 / 255, green: 25 / 255, blue: 237 / 255, alpha: opacity)
        let clear = CGColor(srgbRed: 18 / 255, green: 25 / 255, blue: 237 / 255, alpha: 0)
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [ultramarine, ultramarine, clear] as CFArray,
                                        locations: [0, 0.35, 1]) else { return }
        ctx.saveGState()
        // Wider than tall: text blocks are.
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1, y: max(0.45, rect.height / rect.width + 0.25))
        ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    /// Blurred wallpaper with a faint white tint: frosted glass, with no border and no shadow.
    func glassPlate(_ rect: CGRect, radius: CGFloat, wallpaper: CGImage, blur: Double, tint: Double) {
        let r = cg(rect)
        let input = CIImage(cgImage: wallpaper).clampedToExtent()
        let blurred = input.applyingGaussianBlur(sigma: blur).cropped(to: r)
        guard let glass = ci.createCGImage(blurred, from: r) else { return }
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.clip()
        ctx.draw(glass, in: r)
        ctx.setFillColor(CGColor(gray: 1, alpha: tint))
        ctx.fill(r)
        ctx.restoreGState()
    }

    /// Droppy's Liquid glass under a menu, from what is already on the canvas behind it: that,
    /// blurred, dimmed toward the dark glass the menu is on the shelf, with its soft shadow and the
    /// glass's lit rim. Droppy draws the real thing; this is its picture.
    func liquidGlass(_ rect: CGRect, radius: CGFloat) {
        let r = cg(rect)
        guard let behind = ctx.makeImage() else { return }
        let input = CIImage(cgImage: behind).clampedToExtent()
        let blurred = input.applyingGaussianBlur(sigma: Double(radius) * 0.9).cropped(to: r)
        guard let glass = ci.createCGImage(blurred, from: r) else { return }
        let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -radius * 0.4), blur: radius * 1.6, color: CGColor(gray: 0, alpha: 0.45))
        ctx.addPath(path)
        ctx.setFillColor(CGColor(gray: 0, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.draw(glass, in: r)
        ctx.setFillColor(CGColor(gray: 0.08, alpha: 0.62))
        ctx.fill(r)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerWidth: radius - 0.75, cornerHeight: radius - 0.75, transform: nil))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.14))
        ctx.setLineWidth(1.5)
        ctx.strokePath()
        ctx.restoreGState()
    }

    func text(_ title: NSAttributedString, _ subtitle: NSAttributedString?, in rect: CGRect, alignment: NSTextAlignment) {
        let block = Typeset.compose(title, subtitle, alignment: alignment)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        block.draw(with: cg(rect), options: [.usesLineFragmentOrigin, .usesFontLeading])
        NSGraphicsContext.restoreGraphicsState()
    }

    func image() throws -> CGImage {
        guard let image = ctx.makeImage() else { throw ShotError("cannot finish the canvas") }
        return image
    }
}

// MARK: - Type

/// SF Pro Semibold headlines, sentence case, white on ultramarine.
private enum Typeset {
    static func title(_ string: String, size: CGFloat) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 0.98
        p.paragraphSpacing = size * 0.32
        // A "\n" in the spec is a line break inside the headline, not a new paragraph.
        return NSAttributedString(string: string.replacingOccurrences(of: "\n", with: "\u{2028}"), attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .semibold),
            .foregroundColor: NSColor.white,
            .kern: -size * 0.012,
            .paragraphStyle: p,
        ])
    }

    static func subtitle(_ string: String, size: CGFloat) -> NSAttributedString {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.12
        return NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .medium),
            // Lilac Mist, softened.
            .foregroundColor: NSColor(srgbRed: 241 / 255, green: 240 / 255, blue: 254 / 255, alpha: 0.86),
            .paragraphStyle: p,
        ])
    }

    static func compose(_ title: NSAttributedString, _ subtitle: NSAttributedString?, alignment: NSTextAlignment? = nil) -> NSAttributedString {
        let block = NSMutableAttributedString(attributedString: title)
        if let subtitle {
            block.append(NSAttributedString(string: "\n", attributes: title.attributes(at: 0, effectiveRange: nil)))
            block.append(subtitle)
        }
        if let alignment {
            block.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: block.length)) { value, range, _ in
                let p = ((value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
                p.alignment = alignment
                block.addAttribute(.paragraphStyle, value: p, range: range)
            }
        }
        return block
    }

    static func measure(_ title: NSAttributedString, _ subtitle: NSAttributedString?, width: CGFloat, alignment: NSTextAlignment = .left) -> CGSize {
        let block = compose(title, subtitle, alignment: alignment)
        let r = block.boundingRect(with: CGSize(width: width, height: 10_000), options: [.usesLineFragmentOrigin, .usesFontLeading])
        return CGSize(width: ceil(r.width), height: ceil(r.height))
    }
}

// MARK: - Pixels

private struct Bitmap {
    let width: Int, height: Int
    private let data: [UInt8]

    init(_ image: CGImage) throws {
        width = image.width
        height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw ShotError("cannot read pixels")
        }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        data = bytes
    }

    /// Top-down y.
    func pixel(x: Int, y: Int) -> (UInt8, UInt8, UInt8) {
        let i = (y * width + x) * 4
        return (data[i], data[i + 1], data[i + 2])
    }
}

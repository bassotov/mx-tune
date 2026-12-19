import AppKit
import Metal
import QuartzCore
import SwiftUI

/// `MXTune --snapshot out.png [dark]` renders the panel with sample data, for design review.
/// The screenshot tool (`scripts/screenshots`) compiles this file too and uses `render` for every capture.
enum Snapshot {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count else { return }
        let dark = args.contains("dark")
        NSApplication.shared.setActivationPolicy(.prohibited)
        _ = MouseManager.loadPreview()
        guard let rep = render(SettingsView(), dark: dark),
              let png = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("error: could not render the panel\n".utf8))
            exit(1)
        }
        do {
            try png.write(to: URL(fileURLWithPath: args[i + 1]))
        } catch {
            FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
        exit(0)
    }

    /// A window that always looks key: controls draw their active tint, which an inactive window drops.
    /// It also reports the capture's scale as its backing scale, so text and images rasterise at
    /// the output resolution instead of being drawn at the screen's 2x and scaled up.
    private final class StillWindow: NSWindow {
        var scale: CGFloat = 2
        override var isKeyWindow: Bool { true }
        @objc var hasKeyAppearance: Bool { true }
        override var backingScaleFactor: CGFloat { scale }
    }

    /// Renders `view` offscreen at `scale` pixels per point. `size` nil means the view's fitting size.
    ///
    /// The window is ordered far off every display (WindowServer has to back the hierarchy for glass
    /// and controls to draw) and ordered out after the capture, so nothing ever appears on screen.
    /// The layer tree is drawn with CARenderer rather than `cacheDisplay`, which drops native glass,
    /// control tints and some text colours.
    static func render<V: View>(_ view: V, size: CGSize? = nil, dark: Bool, scale: CGFloat = 2, settle: TimeInterval = 0.8) -> NSBitmapImageRep? {
        let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.appearance = appearance
        let host = NSHostingView(rootView: view.environment(\.colorScheme, dark ? .dark : .light))
        host.wantsLayer = true
        let measured = size ?? host.fittingSize
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: measured)
        let window = StillWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.scale = scale
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.appearance = appearance
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        RunLoop.main.run(until: Date().addingTimeInterval(settle))
        return renderLayers(of: host, scale: scale)
    }

    private static func renderLayers(of view: NSView, scale: CGFloat) -> NSBitmapImageRep? {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        CATransaction.flush()
        let width = Int((view.bounds.width * scale).rounded())
        let height = Int((view.bounds.height * scale).rounded())
        guard width > 0, height > 0, let layer = view.layer,
              let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        let renderer = CARenderer(mtlTexture: texture, options: [
            kCARendererMetalCommandQueue as String: queue,
            kCARendererColorSpace as String: space,
        ])

        // Scale the tree from points to pixels around the layer's anchor.
        let saved = layer.sublayerTransform
        let ax = layer.bounds.width * layer.anchorPoint.x
        let ay = layer.bounds.height * (layer.anchorPoint.y - (layer.isGeometryFlipped ? 1 : 0))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        renderer.layer = layer
        layer.sublayerTransform = CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1),
                                                      CATransform3DMakeTranslation((scale - 1) * ax, (scale - 1) * ay, 0))
        renderer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        CATransaction.commit()
        CATransaction.flush()
        defer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            renderer.layer = nil
            layer.sublayerTransform = saved
            CATransaction.commit()
            CATransaction.flush()
        }

        // Two frames: the first primes backdrops that glass reads.
        let now = CACurrentMediaTime()
        for _ in 0..<2 {
            renderer.beginFrame(atTime: now, timeStamp: nil)
            renderer.addUpdate(renderer.bounds)
            renderer.render()
            renderer.endFrame()
        }
        guard let done = queue.makeCommandBuffer() else { return nil }
        if texture.storageMode == .managed, let blit = done.makeBlitCommandEncoder() {
            blit.synchronize(resource: texture)
            blit.endEncoding()
        }
        done.commit()
        done.waitUntilCompleted()

        let stride = width * 4
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: stride, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let data = ctx.data else { return nil }
        texture.getBytes(data, bytesPerRow: stride, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        // Metal rows run top-down from the layer's flipped origin; flip them to CoreGraphics order.
        let row = UnsafeMutableRawPointer.allocate(byteCount: stride, alignment: 16)
        defer { row.deallocate() }
        for y in 0..<(height / 2) {
            let top = data.advanced(by: y * stride), bottom = data.advanced(by: (height - 1 - y) * stride)
            row.copyMemory(from: top, byteCount: stride)
            top.copyMemory(from: bottom, byteCount: stride)
            bottom.copyMemory(from: row, byteCount: stride)
        }
        guard let image = ctx.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = view.bounds.size
        return rep
    }
}

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px app icon from the game's own art (`SwarmfallApp --icon <file.png>`).
enum IconRenderer {
    static func write(to path: String) {
        let size = 1024
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let S = CGFloat(size)
        let inset: CGFloat = 100
        let tile = CGRect(x: inset, y: inset, width: S - inset * 2, height: S - inset * 2)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: Art.rgb(0, 0, 0, 0.5))
        ctx.addPath(shape)
        ctx.setFillColor(Art.rgb(0.05, 0.02, 0.05))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(shape)
        ctx.clip()
        // Deep space with a nebula wash
        Art.linear(ctx, shape, [Art.rgb(0.02, 0.01, 0.08), Art.rgb(0.18, 0.06, 0.32), Art.rgb(0.05, 0.12, 0.3)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.5, 1])
        var r = SplitMix(seed: 9)
        for _ in 0..<80 {
            let x = inset + CGFloat(r.unit()) * tile.width, y = inset + CGFloat(r.unit()) * tile.height
            let rad = 1.5 + CGFloat(r.unit()) * 2.5
            ctx.setFillColor(Art.rgb(1, 1, 1, 0.4 + CGFloat(r.unit()) * 0.6))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: rad, height: rad))
        }
        // A carrier with two raptors diving, and the lancer firing up at them
        for (x, y, k) in [(330.0, 650.0, 0), (690.0, 650.0, 0), (512.0, 720.0, 1)] as [(CGFloat, CGFloat, Int)] {
            ctx.saveGState()
            if k == 1 {
                ctx.translateBy(x: x - 175, y: y - 175)
                ctx.scaleBy(x: 5, y: 5)
                Art.drawCarrier(ctx, damaged: false)
            } else {
                ctx.translateBy(x: x - 140, y: y - 140)
                ctx.scaleBy(x: 5, y: 5)
                ctx.translateBy(x: 28, y: 28)
                ctx.rotate(by: .pi)
                ctx.translateBy(x: -28, y: -28)
                Art.drawRaptor(ctx)
            }
            ctx.restoreGState()
        }
        Art.stroke(ctx, Art.path([(512, 330), (512, 560)], close: false), Art.rgb(0.5, 0.9, 1, 0.35), 24)
        Art.stroke(ctx, Art.path([(512, 330), (512, 560)], close: false), Art.rgb(0.9, 1, 1), 7)
        Art.radial(ctx, [Art.rgb(0.6, 0.85, 1, 0.9), Art.rgb(0.6, 0.85, 1, 0)], center: CGPoint(x: 512, y: 170), radius: 90)
        ctx.saveGState()
        ctx.translateBy(x: 512 - 150, y: 150)
        ctx.scaleBy(x: 5, y: 5)
        Art.drawLancer(ctx)
        ctx.restoreGState()
        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(1, 1, 1, 0.12), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}

import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// Draws the 1024px app icon from the game's own art (`ZalagaApp --icon <file.png>`).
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
        ctx.interpolationQuality = .high

        // Deep space with layered cosmic nebula glow
        Art.linear(ctx, shape, [Art.rgb(0.02, 0.015, 0.08), Art.rgb(0.14, 0.05, 0.28), Art.rgb(0.04, 0.09, 0.24)],
                   CGPoint(x: 0, y: S - inset), CGPoint(x: 0, y: inset), locations: [0, 0.5, 1])
        Art.radial(ctx, [Art.rgb(0.68, 0.14, 0.78, 0.34), Art.rgb(0.68, 0.14, 0.78, 0)],
                   center: CGPoint(x: 512, y: 705), radius: 320)
        for sx in [268.0, 756.0] as [CGFloat] {
            Art.radial(ctx, [Art.rgb(0.85, 0.12, 0.28, 0.22), Art.rgb(0.85, 0.12, 0.28, 0)],
                       center: CGPoint(x: sx, y: 618), radius: 175)
        }
        Art.radial(ctx, [Art.rgb(0.15, 0.65, 1.0, 0.26), Art.rgb(0.15, 0.65, 1.0, 0)],
                   center: CGPoint(x: 512, y: 240), radius: 260)

        // Crisp multi-sized starfield + sparse cross-star glints
        var r = SplitMix(seed: 9)
        for i in 0..<90 {
            let x = inset + CGFloat(r.unit()) * tile.width
            let y = inset + CGFloat(r.unit()) * tile.height
            let rad = 1.4 + CGFloat(r.unit()) * 2.8
            let alpha = 0.42 + CGFloat(r.unit()) * 0.58
            let col: CGColor = switch i % 5 {
            case 0: Art.rgb(0.72, 0.94, 1.0, alpha)
            case 1: Art.rgb(1.0, 0.92, 0.68, alpha)
            default: Art.rgb(1, 1, 1, alpha)
            }
            ctx.setFillColor(col)
            ctx.fillEllipse(in: CGRect(x: x - rad * 0.5, y: y - rad * 0.5, width: rad, height: rad))
        }
        for (gx, gy, gr) in [(190.0, 775.0, 12.0), (835.0, 760.0, 10.0), (210.0, 325.0, 11.0), (820.0, 340.0, 13.0), (355.0, 445.0, 9.0)] as [(CGFloat, CGFloat, CGFloat)] {
            Art.line(ctx, (gx - gr, gy), (gx + gr, gy), Art.rgb(0.85, 0.95, 1.0, 0.55), 1.6)
            Art.line(ctx, (gx, gy - gr), (gx, gy + gr), Art.rgb(0.85, 0.95, 1.0, 0.55), 1.6)
            ctx.setFillColor(Art.rgb(1, 1, 1, 0.85))
            ctx.fillEllipse(in: CGRect(x: gx - 2, y: gy - 2, width: 4, height: 4))
        }

        func drawSprite(_ key: String, center: CGPoint, size: CGFloat, angle: CGFloat = 0, fallback: (CGContext) -> Void) {
            ctx.saveGState()
            ctx.translateBy(x: center.x, y: center.y)
            if angle != 0 { ctx.rotate(by: angle) }
            ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: Art.rgb(0, 0, 0, 0.55))
            if let img = Art.cgImage(named: key) {
                ctx.draw(img, in: CGRect(x: -size / 2, y: -size / 2, width: size, height: size))
            } else {
                fallback(ctx)
            }
            ctx.restoreGState()
        }

        // Flanking Crimson Drones behind the Queen's shoulders
        drawSprite("raptor", center: CGPoint(x: 268, y: 616), size: 215, angle: -0.20) { c in
            c.translateBy(x: -140, y: -140); c.scaleBy(x: 5, y: 5); c.translateBy(x: 28, y: 28)
            c.rotate(by: .pi); c.translateBy(x: -28, y: -28); Art.drawRaptor(c)
        }
        drawSprite("raptor", center: CGPoint(x: 756, y: 616), size: 215, angle: 0.20) { c in
            c.translateBy(x: -140, y: -140); c.scaleBy(x: 5, y: 5); c.translateBy(x: 28, y: 28)
            c.rotate(by: .pi); c.translateBy(x: -28, y: -28); Art.drawRaptor(c)
        }
        // Queen Boss centered at the top
        drawSprite("carrier", center: CGPoint(x: 512, y: 712), size: 315) { c in
            c.translateBy(x: -175, y: -175); c.scaleBy(x: 5, y: 5); Art.drawCarrier(c, damaged: false)
        }

        // Glowing plasma laser bolt rising toward the Queen's pincers
        Art.radial(ctx, [Art.rgb(0.45, 0.96, 1.0, 0.78), Art.rgb(0.25, 0.88, 1.0, 0)],
                   center: CGPoint(x: 512, y: 408), radius: 46)
        Art.radial(ctx, [Art.rgb(0.8, 1.0, 1.0, 0.85), Art.rgb(0.25, 0.88, 1.0, 0)],
                   center: CGPoint(x: 512, y: 558), radius: 34)
        let boltPath = Art.path([(512, 405), (512, 560)], close: false)
        Art.stroke(ctx, boltPath, Art.rgb(0.25, 0.88, 1.0, 0.30), 34)
        Art.stroke(ctx, boltPath, Art.rgb(0.45, 0.96, 1.0, 0.78), 14)
        Art.stroke(ctx, boltPath, Art.rgb(0.96, 1.0, 1.0), 6)

        // Twin thruster plumes behind the Starfighter nozzles
        Art.radial(ctx, [Art.rgb(0.25, 0.78, 1.0, 0.55), Art.rgb(0.25, 0.78, 1.0, 0)],
                   center: CGPoint(x: 512, y: 160), radius: 105)
        for nx in [495.0, 529.0] as [CGFloat] {
            Art.radial(ctx, [Art.rgb(0.45, 0.92, 1.0, 0.85), Art.rgb(0.25, 0.78, 1.0, 0)],
                       center: CGPoint(x: nx, y: 162), radius: 68)
            Art.radial(ctx, [Art.rgb(0.94, 1.0, 1.0, 0.98), Art.rgb(0.45, 0.92, 1.0, 0)],
                       center: CGPoint(x: nx, y: 162), radius: 26)
        }

        // Player Starfighter prominently at bottom center
        drawSprite("lancer", center: CGPoint(x: 512, y: 282), size: 265) { c in
            c.translateBy(x: -150, y: -150); c.scaleBy(x: 5, y: 5); Art.drawLancer(c)
        }
        ctx.restoreGState()
        Art.stroke(ctx, shape, Art.rgb(0.72, 0.88, 1.0, 0.18), 4)

        guard let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path)
        if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img, nil)
            CGImageDestinationFinalize(dest)
        }
    }
}

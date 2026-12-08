import AppKit
import CoreGraphics
import CoreText
import ImageIO

/// Original procedural vector art + embedded PS5-ready 3D CG character sprites for ZALAGA.
/// Every design is drawn in its own design space (y up) and scaled into the atlas cell.
enum Art {
    typealias Add = (_ name: String, _ w: Int, _ h: Int, _ design: CGSize?, _ draw: @escaping (CGContext) -> Void) -> Void

    static func cgImage(named key: String) -> CGImage? {
        guard let b64 = SpriteBankData.pngBase64[key],
              let data = Data(base64Encoded: b64) as CFData?,
              let src = CGImageSourceCreateWithData(data, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    // MARK: helpers

    static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    static func path(_ pts: [(CGFloat, CGFloat)], close: Bool = true) -> CGPath {
        let p = CGMutablePath()
        guard let f = pts.first else { return p }
        p.move(to: CGPoint(x: f.0, y: f.1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        if close { p.closeSubpath() }
        return p
    }

    static func mirrored(_ pts: [(CGFloat, CGFloat)], about cx: CGFloat) -> [(CGFloat, CGFloat)] {
        pts.map { (2 * cx - $0.0, $0.1) }
    }

    static func linear(_ ctx: CGContext, _ p: CGPath, _ colors: [CGColor], _ a: CGPoint, _ b: CGPoint, locations: [CGFloat]? = nil) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    static func radial(_ ctx: CGContext, _ colors: [CGColor], center: CGPoint, radius: CGFloat, locations: [CGFloat]? = nil,
                       clip: CGPath? = nil) {
        ctx.saveGState()
        if let clip { ctx.addPath(clip); ctx.clip() }
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
        ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
        ctx.restoreGState()
    }

    static func stroke(_ ctx: CGContext, _ p: CGPath, _ c: CGColor, _ w: CGFloat, cap: CGLineCap = .round) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setStrokeColor(c)
        ctx.setLineWidth(w)
        ctx.setLineCap(cap)
        ctx.setLineJoin(.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func fill(_ ctx: CGContext, _ p: CGPath, _ c: CGColor) {
        ctx.saveGState()
        ctx.addPath(p)
        ctx.setFillColor(c)
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func line(_ ctx: CGContext, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), _ c: CGColor, _ w: CGFloat) {
        stroke(ctx, path([a, b], close: false), c, w)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2), transform: nil)
    }

    static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> CGPath {
        r > 0 ? CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil)
              : CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    /// Diagonal hazard stripes clipped to a path.
    static func hazard(_ ctx: CGContext, _ clip: CGPath, from x0: CGFloat, to x1: CGFloat, y0: CGFloat, y1: CGFloat,
                       width: CGFloat, a: CGColor, b: CGColor) {
        ctx.saveGState()
        ctx.addPath(clip)
        ctx.clip()
        ctx.setFillColor(a)
        ctx.fill(CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        ctx.setFillColor(b)
        var x = x0 - (y1 - y0)
        while x < x1 {
            ctx.addPath(path([(x, y0), (x + width, y0), (x + width + (y1 - y0), y1), (x + (y1 - y0), y1)]))
            ctx.fillPath()
            x += width * 2
        }
        ctx.restoreGState()
    }

    static func rivets(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], r: CGFloat) {
        for p in pts {
            radial(ctx, [rgb(0.85, 0.87, 0.9), rgb(0.3, 0.32, 0.36)], center: CGPoint(x: p.0 - r * 0.3, y: p.1 + r * 0.3), radius: r * 1.2,
                   clip: circle(p.0, p.1, r))
        }
    }

    static func text(_ ctx: CGContext, _ s: String, at p: CGPoint, size: CGFloat, color: CGColor, font: String = "AvenirNextCondensed-Heavy",
                     kern: CGFloat = 0) {
        let f = CTFontCreateWithName(font as CFString, size, nil)
        let attr = NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): f,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            NSAttributedString.Key(kCTKernAttributeName as String): kern
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: p.x - CGFloat(w) / 2, y: p.y)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    // Palette
    static let steelLight = rgb(0.80, 0.83, 0.88)
    static let steelMid = rgb(0.46, 0.49, 0.56)
    static let steelDark = rgb(0.17, 0.18, 0.22)
    static let ink = rgb(0.05, 0.05, 0.07)
    static let amber = rgb(1.0, 0.68, 0.12)
    static let hazardDark = rgb(0.1, 0.1, 0.1)

    // MARK: registry

    static func register(_ add: Add) {
        add("white", 8, 8, nil) { ctx in
            ctx.setFillColor(rgb(1, 1, 1)); ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        func addHiRes(_ name: String, _ w: Int, _ h: Int, fallbackDesign: CGSize, _ fallback: @escaping (CGContext) -> Void) {
            if let img = cgImage(named: name) {
                add(name, w, h, nil) { ctx in
                    ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
                }
            } else {
                add(name, w, h, fallbackDesign, fallback)
            }
        }
        addHiRes("lancer", 256, 256, fallbackDesign: CGSize(width: 60, height: 60), drawLancer)
        add("lancerGlow", 240, 240, CGSize(width: 60, height: 60), drawLancerGlow)
        addHiRes("skitter", 256, 256, fallbackDesign: CGSize(width: 50, height: 50), drawSkitter)
        add("skitterGlow", 200, 200, CGSize(width: 50, height: 50), drawSkitterGlow)
        addHiRes("raptor", 256, 256, fallbackDesign: CGSize(width: 56, height: 56), drawRaptor)
        add("raptorGlow", 220, 220, CGSize(width: 56, height: 56), drawRaptorGlow)
        addHiRes("carrier", 288, 288, fallbackDesign: CGSize(width: 70, height: 70)) { ctx in drawCarrier(ctx, damaged: false) }
        addHiRes("carrierHurt", 288, 288, fallbackDesign: CGSize(width: 70, height: 70)) { ctx in drawCarrier(ctx, damaged: true) }
        add("carrierGlow", 280, 280, CGSize(width: 70, height: 70), drawCarrierGlow)
        addHiRes("splitter", 256, 256, fallbackDesign: CGSize(width: 56, height: 56), drawSplitter)
        add("splitterGlow", 220, 220, CGSize(width: 56, height: 56), drawSplitterGlow)
        add("shard", 120, 120, CGSize(width: 30, height: 30), drawShard)
        add("capsuleTwin", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawCapsule(ctx, twin: true) }
        add("capsuleShield", 160, 160, CGSize(width: 40, height: 40)) { ctx in drawCapsule(ctx, twin: false) }
        add("shieldBubble", 320, 320, CGSize(width: 100, height: 100), drawShieldBubble)
        add("dot", 128, 128, CGSize(width: 1, height: 1), drawDot)
        add("spark", 128, 32, CGSize(width: 4, height: 1), drawSpark)
        add("smoke", 128, 128, CGSize(width: 1, height: 1), drawSmoke)
        add("ring", 256, 256, CGSize(width: 1, height: 1), drawRing)
        add("flare", 256, 256, CGSize(width: 1, height: 1), drawFlare)
        add("beam", 64, 64, CGSize(width: 1, height: 1), drawBeam)
        add("bolt", 128, 48, CGSize(width: 8, height: 3), drawBolt)
        add("reticle", 160, 160, CGSize(width: 100, height: 100), drawReticle)
        for i in 0..<4 {
            add("debris\(i)", 96, 96, CGSize(width: 20, height: 20)) { ctx in drawDebris(ctx, seed: i) }
        }
        add("logo", 2400, 520, CGSize(width: 1200, height: 260), drawLogo)
        add("vignetteBar", 256, 64, CGSize(width: 1, height: 1), drawBar)
        RetroArt.register(add)
    }

    // MARK: Effects

    static func drawDot(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.5), rgb(1, 1, 1, 0.12), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5),
               radius: 0.5, locations: [0, 0.2, 0.55, 1])
    }

    static func drawSpark(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 0.25)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 2, y: 2), radius: 2, locations: [0, 0.3, 1])
        ctx.restoreGState()
    }

    static func drawSmoke(_ ctx: CGContext) {
        var r = SplitMix(seed: 7)
        for _ in 0..<26 {
            let x = 0.5 + (r.unit() - 0.5) * 0.4, y = 0.5 + (r.unit() - 0.5) * 0.4
            let rad = 0.12 + r.unit() * 0.22
            radial(ctx, [rgb(1, 1, 1, 0.22), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: y), radius: rad)
        }
    }

    static func drawRing(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.3), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, locations: [0, 0.6, 0.82, 0.9, 1])
    }

    static func drawFlare(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 0.5, y: 0.5), radius: 0.18)
        for a in [0.0, CGFloat.pi / 2] {
            ctx.saveGState()
            ctx.translateBy(x: 0.5, y: 0.5)
            ctx.rotate(by: a)
            ctx.scaleBy(x: 1, y: 0.04)
            radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: .zero, radius: 0.5)
            ctx.restoreGState()
        }
    }

    static func drawBeam(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.35), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.3, 0.5, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1), options: [])
    }

    static func drawBolt(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: 3.0 / 8.0)
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.6), rgb(1, 1, 1, 0)], center: CGPoint(x: 4, y: 4), radius: 4, locations: [0, 0.35, 1])
        ctx.restoreGState()
    }

    static func drawReticle(_ ctx: CGContext) {
        stroke(ctx, circle(50, 50, 30), rgb(1, 1, 1, 0.9), 3)
        for k in 0..<4 {
            let a = CGFloat(k) * .pi / 2
            line(ctx, (50 + cos(a) * 36, 50 + sin(a) * 36), (50 + cos(a) * 46, 50 + sin(a) * 46), rgb(1, 1, 1, 0.9), 4)
        }
        fill(ctx, circle(50, 50, 3), rgb(1, 1, 1))
    }

    static func drawDebris(_ ctx: CGContext, seed: Int) {
        var r = SplitMix(seed: UInt64(seed + 11))
        var pts: [(CGFloat, CGFloat)] = []
        let n = 5 + seed % 3
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi + CGFloat(r.unit()) * 0.5
            let rad = 4 + CGFloat(r.unit()) * 5.5
            pts.append((10 + cos(a) * rad, 10 + sin(a) * rad))
        }
        let p = path(pts)
        linear(ctx, p, [steelLight, steelMid, steelDark], CGPoint(x: 3, y: 17), CGPoint(x: 17, y: 3))
        stroke(ctx, p, ink, 0.8)
        if seed % 2 == 0 {
            hazard(ctx, p, from: 2, to: 18, y0: 9, y1: 12, width: 1.5, a: amber, b: hazardDark)
        }
    }

    static func drawBar(_ ctx: CGContext) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1, 0), rgb(1, 1, 1, 1), rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)] as CFArray,
                           locations: [0, 0.18, 0.82, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1, y: 0), options: [])
    }

    // All craft are drawn top-down, nose pointing up (+y).

    // MARK: Lancer — the player's cannon ship

    static func drawLancer(_ ctx: CGContext) {
        // Outrigger pods
        for s: CGFloat in [-1, 1] {
            let pod = path([(30 + s * 17, 8), (30 + s * 23, 8), (30 + s * 24, 30), (30 + s * 21, 40), (30 + s * 17, 30)])
            linear(ctx, pod, [rgb(0.85, 0.87, 0.92), rgb(0.35, 0.37, 0.44)], CGPoint(x: 30 + s * 24, y: 40), CGPoint(x: 30 + s * 17, y: 8))
            stroke(ctx, pod, ink, 1)
            fill(ctx, rect(30 + s * 20 - 1.5, 38, 3, 9, r: 1), steelMid)
            fill(ctx, rect(30 + s * 20 - 2.5, 6, 5, 3, r: 1), rgb(0.15, 0.15, 0.17))
        }
        // Wings joining the pods
        let wing = path([(8, 18), (52, 18), (44, 28), (16, 28)])
        linear(ctx, wing, [rgb(0.25, 0.4, 0.75), rgb(0.1, 0.16, 0.35)], CGPoint(x: 0, y: 28), CGPoint(x: 0, y: 18))
        stroke(ctx, wing, ink, 1)
        // Central hull: long arrowhead
        let hull = path([(30, 57), (36, 40), (37, 14), (33, 5), (27, 5), (23, 14), (24, 40)])
        linear(ctx, hull, [rgb(0.95, 0.96, 0.98), rgb(0.62, 0.65, 0.72), rgb(0.3, 0.32, 0.38)],
               CGPoint(x: 23, y: 50), CGPoint(x: 37, y: 6), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.2)
        // Orange spine stripe and cannon
        fill(ctx, path([(30, 52), (31.5, 44), (31.5, 20), (28.5, 20), (28.5, 44)]), rgb(1, 0.55, 0.12))
        fill(ctx, rect(28.8, 54, 2.4, 6, r: 1), steelDark)
        // Cockpit
        let canopy = path([(30, 36), (33, 30), (32.5, 22), (27.5, 22), (27, 30)])
        linear(ctx, canopy, [rgb(0.6, 0.92, 1), rgb(0.05, 0.25, 0.45)], CGPoint(x: 28, y: 36), CGPoint(x: 32, y: 22))
        stroke(ctx, canopy, ink, 0.9)
        fill(ctx, path([(28.6, 32), (30, 34), (29.4, 27)]), rgb(1, 1, 1, 0.7))
        // Engine bells
        for x: CGFloat in [27.5, 32.5] { fill(ctx, rect(x - 1.8, 2, 3.6, 4, r: 1), rgb(0.2, 0.2, 0.22)) }
    }

    static func drawLancerGlow(_ ctx: CGContext) {
        for x: CGFloat in [27.5, 32.5, 10, 50] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: 4), radius: 5) }
        radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: 30, y: 29), radius: 5)
    }

    // MARK: Skitter — small blade-legged drone

    static func drawSkitter(_ ctx: CGContext) {
        // Four swept blades
        for (s, up) in [(-1.0, 1.0), (1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] as [(CGFloat, CGFloat)] {
            let blade = path([(25 + s * 5, 25 + up * 3), (25 + s * 22, 25 + up * 14), (25 + s * 20, 25 + up * 8), (25 + s * 6, 25 - up * 1)])
            linear(ctx, blade, [rgb(0.55, 0.85, 1), rgb(0.12, 0.35, 0.6)], CGPoint(x: 25, y: 25), CGPoint(x: 25 + s * 22, y: 25 + up * 14))
            stroke(ctx, blade, ink, 0.9)
        }
        // Hex core
        var pts: [(CGFloat, CGFloat)] = []
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3 + .pi / 2
            pts.append((25 + cos(a) * 10, 25 + sin(a) * 11))
        }
        let core = path(pts)
        linear(ctx, core, [rgb(1, 0.92, 0.45), rgb(0.75, 0.5, 0.08), rgb(0.3, 0.18, 0.02)],
               CGPoint(x: 18, y: 35), CGPoint(x: 32, y: 15), locations: [0, 0.5, 1])
        stroke(ctx, core, ink, 1.2)
        // Sensor eye and mandible
        fill(ctx, circle(25, 28, 3.4), rgb(0.08, 0.04, 0.02))
        fill(ctx, path([(21, 15), (25, 10), (29, 15), (25, 17)]), steelDark)
        line(ctx, (21, 34), (18, 41), steelMid, 1)
        line(ctx, (29, 34), (32, 41), steelMid, 1)
    }

    static func drawSkitterGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 25, y: 28), radius: 5)
        for x: CGFloat in [18, 32] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: 41), radius: 2.5) }
    }

    // MARK: Raptor — swept, serrated wing interceptor

    static func drawRaptor(_ ctx: CGContext) {
        for s: CGFloat in [-1, 1] {
            let wing = path([(28 + s * 4, 38), (28 + s * 26, 22), (28 + s * 24, 16), (28 + s * 18, 18), (28 + s * 20, 10),
                             (28 + s * 13, 13), (28 + s * 14, 5), (28 + s * 6, 14)])
            linear(ctx, wing, [rgb(1, 0.4, 0.55), rgb(0.62, 0.08, 0.25), rgb(0.25, 0.02, 0.08)],
                   CGPoint(x: 28 + s * 6, y: 36), CGPoint(x: 28 + s * 24, y: 8), locations: [0, 0.5, 1])
            stroke(ctx, wing, ink, 1)
            line(ctx, (28 + s * 8, 30), (28 + s * 22, 20), rgb(1, 0.85, 0.9, 0.5), 0.8)
        }
        let body = path([(28, 52), (33, 38), (32, 14), (28, 8), (24, 14), (23, 38)])
        linear(ctx, body, [rgb(0.85, 0.85, 0.92), rgb(0.35, 0.35, 0.45)], CGPoint(x: 23, y: 48), CGPoint(x: 33, y: 10))
        stroke(ctx, body, ink, 1.1)
        // Twin eyes and prow blade
        for x: CGFloat in [26, 30] { fill(ctx, circle(x, 36, 1.8), rgb(0.1, 0.02, 0.04)) }
        fill(ctx, path([(28, 52), (29.5, 46), (26.5, 46)]), rgb(1, 0.8, 0.3))
        hazard(ctx, rect(24.5, 20, 7, 6), from: 24.5, to: 31.5, y0: 20, y1: 26, width: 2, a: amber, b: hazardDark)
    }

    static func drawRaptorGlow(_ ctx: CGContext) {
        for x: CGFloat in [26, 30] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: x, y: 36), radius: 3.4) }
        for s: CGFloat in [-1, 1] { radial(ctx, [rgb(1, 1, 1, 0.9), rgb(1, 1, 1, 0)], center: CGPoint(x: 28 + s * 25, y: 19), radius: 3) }
    }

    // MARK: Carrier — armoured flagship with grapple mandibles

    static func drawCarrier(_ ctx: CGContext, damaged: Bool) {
        let hullA = damaged ? rgb(0.75, 0.45, 0.85) : rgb(0.45, 0.9, 0.7)
        let hullB = damaged ? rgb(0.35, 0.12, 0.42) : rgb(0.08, 0.42, 0.32)
        let hullC = damaged ? rgb(0.12, 0.03, 0.14) : rgb(0.02, 0.14, 0.1)
        // Mandibles
        for s: CGFloat in [-1, 1] {
            let m = path([(35 + s * 10, 52), (35 + s * 20, 64), (35 + s * 14, 68), (35 + s * 6, 58)])
            linear(ctx, m, [steelLight, steelDark], CGPoint(x: 35, y: 68), CGPoint(x: 35 + s * 20, y: 52))
            stroke(ctx, m, ink, 1)
        }
        // Side nacelles
        for s: CGFloat in [-1, 1] {
            let n = path([(35 + s * 24, 14), (35 + s * 33, 18), (35 + s * 33, 44), (35 + s * 26, 52), (35 + s * 22, 40)])
            linear(ctx, n, [hullA, hullB, hullC], CGPoint(x: 35 + s * 33, y: 50), CGPoint(x: 35 + s * 22, y: 14), locations: [0, 0.5, 1])
            stroke(ctx, n, ink, 1.1)
            fill(ctx, rect(35 + s * 28 - 2, 10, 4, 6, r: 1), steelDark)
        }
        // Main hull: elongated hexagon with armour plates
        let hull = path([(35, 62), (52, 50), (52, 20), (35, 6), (18, 20), (18, 50)])
        linear(ctx, hull, [hullA, hullB, hullC], CGPoint(x: 20, y: 60), CGPoint(x: 50, y: 8), locations: [0, 0.5, 1])
        stroke(ctx, hull, ink, 1.5)
        let plate = path([(35, 52), (45, 45), (45, 24), (35, 15), (25, 24), (25, 45)])
        stroke(ctx, plate, rgb(0, 0, 0, 0.45), 1)
        for (a, b) in [((35.0, 62.0), (35.0, 52.0)), ((18.0, 35.0), (25.0, 35.0)), ((52.0, 35.0), (45.0, 35.0)), ((35.0, 6.0), (35.0, 15.0))] {
            line(ctx, (CGFloat(a.0), CGFloat(a.1)), (CGFloat(b.0), CGFloat(b.1)), rgb(0, 0, 0, 0.45), 0.9)
        }
        // Command eye
        fill(ctx, circle(35, 40, 6), rgb(0.05, 0.02, 0.03))
        stroke(ctx, circle(35, 40, 6), rgb(0.85, 0.85, 0.9), 1.2)
        rivets(ctx, [(28, 28), (42, 28), (28, 48), (42, 48)], r: 1.3)
        if damaged {
            line(ctx, (24, 30), (31, 22), rgb(0, 0, 0, 0.8), 1.3)
            line(ctx, (31, 22), (29, 16), rgb(0, 0, 0, 0.8), 1.1)
            line(ctx, (44, 46), (39, 52), rgb(0, 0, 0, 0.8), 1.3)
            radial(ctx, [rgb(1, 0.5, 0.1, 0.7), rgb(1, 0.3, 0.05, 0)], center: CGPoint(x: 28, y: 24), radius: 7)
        }
    }

    static func drawCarrierGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0)], center: CGPoint(x: 35, y: 40), radius: 9, locations: [0, 0.5, 1])
        for s: CGFloat in [-1, 1] { radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 35 + s * 28, y: 9), radius: 5) }
    }

    // MARK: Splitter and its shards

    static func splitterFacet(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)], _ light: CGFloat) {
        let p = path(pts)
        linear(ctx, p, [rgb(1, 0.85 * light + 0.1, 0.3 * light), rgb(0.6 * light, 0.28 * light, 0.02)],
               CGPoint(x: pts[0].0, y: pts[0].1), CGPoint(x: pts[2].0, y: pts[2].1))
        stroke(ctx, p, ink, 1.1)
    }

    static func drawSplitter(_ ctx: CGContext) {
        let c: (CGFloat, CGFloat) = (28, 26)
        splitterFacet(ctx, [(28, 54), c, (8, 12)], 1.0)
        splitterFacet(ctx, [(28, 54), (48, 12), c], 0.75)
        splitterFacet(ctx, [(8, 12), c, (48, 12)], 0.55)
        fill(ctx, circle(28, 26, 4.5), rgb(0.1, 0.04, 0.02))
        stroke(ctx, circle(28, 26, 4.5), rgb(1, 0.9, 0.6), 1)
    }

    static func drawSplitterGlow(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 1), rgb(1, 1, 1, 0)], center: CGPoint(x: 28, y: 26), radius: 7)
    }

    static func drawShard(_ ctx: CGContext) {
        splitterFacet(ctx, [(15, 28), (24, 6), (6, 6)], 1.0)
    }

    // MARK: Salvage capsules and the shield

    static func drawCapsule(_ ctx: CGContext, twin: Bool) {
        var pts: [(CGFloat, CGFloat)] = []
        for k in 0..<6 {
            let a = CGFloat(k) * .pi / 3
            pts.append((20 + cos(a) * 15, 20 + sin(a) * 15))
        }
        let hex = path(pts)
        let tint = twin ? rgb(1, 0.65, 0.15) : rgb(0.3, 0.85, 1)
        linear(ctx, hex, [steelLight, steelMid, steelDark], CGPoint(x: 8, y: 34), CGPoint(x: 32, y: 6), locations: [0, 0.5, 1])
        stroke(ctx, hex, ink, 1.3)
        fill(ctx, circle(20, 20, 9), tint)
        stroke(ctx, circle(20, 20, 9), ink, 1)
        text(ctx, twin ? "T" : "S", at: CGPoint(x: 20, y: 15), size: 12, color: rgb(0.05, 0.05, 0.08))
    }

    static func drawShieldBubble(_ ctx: CGContext) {
        radial(ctx, [rgb(1, 1, 1, 0), rgb(1, 1, 1, 0.06), rgb(1, 1, 1, 0.4), rgb(1, 1, 1, 0.95), rgb(1, 1, 1, 0)],
               center: CGPoint(x: 50, y: 50), radius: 48, locations: [0, 0.55, 0.85, 0.95, 1])
    }

    // MARK: Logo

    static func drawLogo(_ ctx: CGContext) {
        let font = CTFontCreateWithName("AvenirNextCondensed-HeavyItalic" as CFString, 220, nil)
        let attr = NSAttributedString(string: "ZALAGA", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): 20
        ])
        let line = CTLineCreateWithAttributedString(attr)
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        let origin = CGPoint(x: (1200 - CGFloat(w)) / 2 + 10, y: 64)
        // Falling streaks behind the letters
        let streakCount = 7
        let span = max(CGFloat(w) - 50, 100)
        for k in 0..<streakCount {
            let x = origin.x + 25 + CGFloat(k) * (span / CGFloat(streakCount - 1))
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [rgb(1, 0.3, 0.6, 0), rgb(1, 0.4, 0.7, 0.5)] as CFArray, locations: nil)!
            ctx.saveGState()
            ctx.clip(to: CGRect(x: x, y: 20 + CGFloat(k % 3) * 20, width: 5, height: 220))
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 260), end: CGPoint(x: 0, y: 20), options: [])
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setLineJoin(.round)
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(18)
        ctx.setStrokeColor(rgb(1, 0.3, 0.65, 0.3))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.setLineWidth(8)
        ctx.setStrokeColor(rgb(0.06, 0.02, 0.06, 1))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.clip)
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: [rgb(1, 1, 1), rgb(0.6, 0.9, 1), rgb(0.35, 0.4, 1), rgb(1, 0.35, 0.65), rgb(1, 0.85, 0.5)] as CFArray,
                           locations: [0, 0.35, 0.52, 0.7, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 225), end: CGPoint(x: 0, y: 64), options: [])
        ctx.setFillColor(rgb(0.05, 0.02, 0.08, 0.45))
        for k in 0..<5 { ctx.fill(CGRect(x: 0, y: 92 + CGFloat(k) * 9, width: 1200, height: 2.2)) }
        ctx.restoreGState()

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.setTextDrawingMode(.stroke)
        ctx.setLineWidth(1.6)
        ctx.setStrokeColor(rgb(1, 1, 1, 0.7))
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }
}

/// Tiny deterministic generator for art.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

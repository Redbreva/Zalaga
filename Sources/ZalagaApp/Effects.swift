import Foundation
import simd
import ZalagaCore

struct Particle {
    var p: SIMD2<Float>
    var v: SIMD2<Float>
    var life: Float
    var maxLife: Float
    var size0: Float
    var size1: Float
    var c0: RGBA
    var c1: RGBA
    var sprite: Int
    var rot: Float = 0
    var spin: Float = 0
    var drag: Float = 0
    var gravity: Float = 0
    var stretch: Float = 0
    var bounce = false
}

struct FlashLight {
    var p: SIMD2<Float>
    var color: RGBA
    var intensity: Float
    var radius: Float
    var life: Float
    var maxLife: Float
}

struct FloatingText {
    var p: SIMD2<Float>
    var text: String
    var life: Float
    var color: RGBA
}

/// Visual-only effects: particles, flashes, shake, floating score text.
final class Effects {
    static let spriteNames = ["dot", "spark", "smoke", "ring", "flare", "debris0", "debris1", "debris2", "debris3", "bolt", "white"]
    enum S { static let dot = 0, spark = 1, smoke = 2, ring = 3, flare = 4, debris = 5, bolt = 9, white = 10 }

    var particles: [Particle] = []
    var lights: [FlashLight] = []
    var texts: [FloatingText] = []
    var shake: Float = 0
    var screenFlash = RGBA(0, 0, 0, 0)
    private var rng = SplitMix(seed: 99)

    init() { particles.reserveCapacity(6000) }

    func reset() {
        particles.removeAll(keepingCapacity: true)
        lights.removeAll()
        texts.removeAll()
        shake = 0
        screenFlash = .zero
    }

    func r(_ lo: Float, _ hi: Float) -> Float { lo + (hi - lo) * Float(rng.unit()) }

    func add(_ p: Particle) {
        if particles.count < 6000 { particles.append(p) }
    }

    // MARK: Emitters

    func exhaust(at pos: SIMD2<Float>, dir: SIMD2<Float>, shipVel: SIMD2<Float>, amount: Float, dt: Float) {
        let rate = 260 * amount
        var n = Int(rate * dt)
        if r(0, 1) < rate * dt - Float(n) { n += 1 }
        for _ in 0..<n {
            let spread = r(-0.22, 0.22)
            let d = SIMD2(dir.x * cosf(spread) - dir.y * sinf(spread), dir.x * sinf(spread) + dir.y * cosf(spread))
            let speed = r(150, 240) * (0.6 + 0.4 * amount)
            let life = r(0.25, 0.5)
            add(Particle(p: pos + d * r(0, 5), v: shipVel * 0.4 + d * speed, life: life, maxLife: life,
                         size0: r(4, 6), size1: r(10, 16),
                         c0: glow(color(0.55, 0.8, 1.0), 1.5), c1: glow(color(1.0, 0.35, 0.08), 0.0),
                         sprite: S.dot, drag: 2.5))
        }
        if r(0, 1) < amount * dt * 40 {
            let life = r(0.6, 1.1)
            add(Particle(p: pos + dir * 10, v: shipVel * 0.3 + dir * r(50, 90), life: life, maxLife: life,
                         size0: 8, size1: r(26, 40), c0: color(0.55, 0.55, 0.6, 0.18), c1: color(0.3, 0.3, 0.34, 0),
                         sprite: S.smoke, rot: r(0, 6), spin: r(-1, 1), drag: 1.8))
        }
    }

    func sparks(at pos: SIMD2<Float>, normal: SIMD2<Float>, count: Int, tint: RGBA, speed: Float = 180) {
        for _ in 0..<count {
            let a = atan2f(normal.y, normal.x) + r(-1.2, 1.2)
            let v = SIMD2(cosf(a), sinf(a)) * r(speed * 0.3, speed)
            let life = r(0.15, 0.45)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(5, 9), size1: 2,
                         c0: glow(tint, 3), c1: glow(tint, 0), sprite: S.spark, drag: 2, gravity: 160, stretch: 1, bounce: true))
        }
        add(Particle(p: pos, v: .zero, life: 0.12, maxLife: 0.12, size0: 22, size1: 8, c0: glow(tint, 2.5), c1: glow(tint, 0),
                     sprite: S.dot))
    }

    func retroSparks(at pos: SIMD2<Float>, count: Int) {
        let palette = [color(1, 0.94, 0.2), color(0.16, 0.96, 1), color(1, 1, 1), color(1, 0.2, 0.92)]
        for i in 0..<count {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(60, 180)
            let life = r(0.18, 0.35)
            let c = palette[i % palette.count]
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: 5, size1: 3, c0: c, c1: c, sprite: S.white, drag: 2.0))
        }
    }

    func retroExplosion(at pos: SIMD2<Float>, size: Float) {
        let palette = [
            color(1.0, 0.94, 0.18),
            color(1.0, 0.18, 0.16),
            color(0.15, 0.96, 1.0),
            color(0.18, 0.45, 1.0),
            color(1.0, 0.22, 0.94),
            color(1.0, 1.0, 1.0)
        ]
        let ringCount = size > 0.9 ? 3 : 2
        for ringIdx in 0..<ringCount {
            let n = (ringIdx == 0 ? 10 : (ringIdx == 1 ? 16 : 20))
            let baseSpeed: Float = (ringIdx == 0 ? 55 : (ringIdx == 1 ? 115 : 175)) * (0.7 + 0.35 * size)
            for k in 0..<n {
                let a = Float(k) / Float(n) * 6.283 + Float(ringIdx) * 0.25 + r(-0.18, 0.18)
                let sp = baseSpeed * r(0.85, 1.15)
                let v = SIMD2(cosf(a), sinf(a)) * sp
                let life = r(0.26, 0.52)
                let c = palette[(k + ringIdx) % palette.count]
                let sz: Float = size > 0.9 ? r(5, 8) : r(4, 6.5)
                add(Particle(p: pos + v * 0.04, v: v, life: life, maxLife: life, size0: sz, size1: 3,
                             c0: c, c1: c * 0.6, sprite: S.white, drag: 2.2))
            }
        }
    }

    func muzzle(at pos: SIMD2<Float>, angle: Float, tint: RGBA) {
        add(Particle(p: pos, v: .zero, life: 0.08, maxLife: 0.08, size0: 26, size1: 10, c0: glow(tint, 3), c1: glow(tint, 0),
                     sprite: S.flare, rot: angle))
        flash(at: pos, color: tint, intensity: 1.2, radius: 140, life: 0.12)
    }

    func explosion(at pos: SIMD2<Float>, size: Float, tint: RGBA, debris: Int, gravity: Float) {
        flash(at: pos, color: color(1.0, 0.7, 0.4), intensity: 3.5 * size, radius: 380 * size, life: 0.7 + 0.3 * size)
        shake = max(shake, 7 * size)
        // Core flash
        add(Particle(p: pos, v: .zero, life: 0.25, maxLife: 0.25, size0: 90 * size, size1: 160 * size,
                     c0: glow(color(1, 0.95, 0.85), 3), c1: glow(color(1, 0.5, 0.1), 0), sprite: S.flare, rot: r(0, 3)))
        // Shock ring
        add(Particle(p: pos, v: .zero, life: 0.5, maxLife: 0.5, size0: 20, size1: 260 * size,
                     c0: glow(tint, 1.8), c1: glow(tint, 0), sprite: S.ring))
        // Fireballs
        for _ in 0..<Int(34 * size) {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(20, 170) * size
            let life = r(0.4, 0.9)
            add(Particle(p: pos + v * 0.05, v: v, life: life, maxLife: life, size0: r(16, 30) * size, size1: r(40, 70) * size,
                         c0: glow(color(1, 0.85, 0.5), 2.6), c1: glow(color(0.9, 0.2, 0.05), 0), sprite: S.dot, drag: 3))
        }
        // Smoke
        for _ in 0..<Int(18 * size) {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(10, 70) * size
            let life = r(1.2, 2.4)
            add(Particle(p: pos, v: v + SIMD2(0, 20), life: life, maxLife: life, size0: r(20, 34) * size, size1: r(70, 110) * size,
                         c0: color(0.25, 0.22, 0.22, 0.55), c1: color(0.1, 0.1, 0.12, 0), sprite: S.smoke, rot: r(0, 6), spin: r(-0.8, 0.8),
                         drag: 1.6))
        }
        // Sparks
        for _ in 0..<Int(40 * size) {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(120, 420) * size
            let life = r(0.3, 0.9)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(8, 14), size1: 2,
                         c0: glow(color(1, 0.8, 0.4), 3), c1: glow(color(1, 0.3, 0.1), 0), sprite: S.spark,
                         drag: 1.2, gravity: gravity, stretch: 1, bounce: true))
        }
        // Debris
        for _ in 0..<debris {
            let a = r(0, 6.283)
            let v = SIMD2(cosf(a), sinf(a)) * r(60, 260)
            let life = r(1.4, 2.6)
            add(Particle(p: pos, v: v, life: life, maxLife: life, size0: r(6, 12), size1: r(5, 10),
                         c0: color(1, 1, 1, 1), c1: color(0.6, 0.6, 0.6, 1), sprite: S.debris + Int(r(0, 3.99)),
                         rot: r(0, 6), spin: r(-12, 12), drag: 0.3, gravity: gravity, bounce: true))
        }
    }

    func flash(at pos: SIMD2<Float>, color c: RGBA, intensity: Float, radius: Float, life: Float) {
        lights.append(FlashLight(p: pos, color: c, intensity: intensity, radius: radius, life: life, maxLife: life))
        if lights.count > 24 { lights.removeFirst(lights.count - 24) }
    }

    func smokePuff(at pos: SIMD2<Float>, tint: RGBA, rise: Float = 30) {
        let life = r(1.6, 2.8)
        add(Particle(p: pos, v: SIMD2(r(-6, 6), rise + r(0, 12)), life: life, maxLife: life, size0: r(8, 14), size1: r(40, 60),
                     c0: tint, c1: RGBA(tint.x * 0.5, tint.y * 0.5, tint.z * 0.5, 0), sprite: S.smoke, rot: r(0, 6),
                     spin: r(-0.4, 0.4), drag: 0.4))
    }

    func stream(from a: SIMD2<Float>, to b: SIMD2<Float>, tint: RGBA, rate: Float, dt: Float) {
        var n = Int(rate * dt)
        if r(0, 1) < rate * dt - Float(n) { n += 1 }
        for _ in 0..<n {
            let life: Float = r(0.25, 0.4)
            let start = a + SIMD2(r(-8, 8), r(-4, 4))
            add(Particle(p: start, v: (b - start) / life, life: life, maxLife: life, size0: r(4, 7), size1: 2,
                         c0: glow(tint, 2.5), c1: glow(tint, 0.4), sprite: S.dot))
        }
    }

    func score(_ points: Int, at p: SIMD2<Float>) {
        texts.append(FloatingText(p: p, text: "\(points)", life: 1.4, color: color(1, 0.95, 0.7)))
    }

    // MARK: Update / draw

    func update(dt: Float) {
        shake = max(0, shake - dt * 14)
        screenFlash *= max(0, 1 - dt * 3.5)
        var i = 0
        while i < particles.count {
            var p = particles[i]
            p.life -= dt
            if p.life <= 0 {
                particles.swapAt(i, particles.count - 1)
                particles.removeLast()
                continue
            }
            p.v.y -= p.gravity * dt
            p.v *= max(0, 1 - p.drag * dt)
            let next = p.p + p.v * dt
            p.p = next
            p.rot += p.spin * dt
            particles[i] = p
            i += 1
        }
        lights = lights.compactMap { l in
            var l = l
            l.life -= dt
            return l.life > 0 ? l : nil
        }
        texts = texts.compactMap { t in
            var t = t
            t.life -= dt
            t.p.y += 40 * dt
            return t.life > 0 ? t : nil
        }
    }

    func draw(into batch: inout SpriteBatch, additiveOnly: Bool? = nil, xScale: Float = 1) {
        for p in particles {
            let t = 1 - p.life / p.maxLife
            let size = p.size0 + (p.size1 - p.size0) * t
            let c = lerp(p.c0, p.c1, t)
            let name = Effects.spriteNames[p.sprite]
            let px = p.p.x * xScale, py = p.p.y
            if p.stretch > 0 {
                let speed = simd_length(p.v)
                let len = max(size, speed * 0.035 * p.stretch + size)
                batch.sprite(name, x: px, y: py, w: len, h: max(2, size * 0.45), rotation: atan2f(p.v.y, p.v.x), color: c)
            } else {
                batch.sprite(name, x: px, y: py, w: size, h: size, rotation: p.rot, color: c)
            }
        }
    }

    func drawTexts(into batch: inout SpriteBatch, xScale: Float = 1) {
        for t in texts {
            let a = min(1, t.life * 2)
            batch.text(t.text, x: t.p.x * xScale, y: t.p.y, size: 15, style: .display, align: .center,
                       color: RGBA(t.color.x * a, t.color.y * a, t.color.z * a, a))
        }
    }
}

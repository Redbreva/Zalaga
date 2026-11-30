import AppKit
import simd
import SwarmfallCore

@inline(__always) func v2(_ v: Vec2) -> SIMD2<Float> { SIMD2(Float(v.x), Float(v.y)) }

protocol GameSceneHost: AnyObject {
    func toggleFullscreen()
    func quitApp()
}

struct Banner {
    var title: String
    var subtitle: String
    var time: Double
    var duration: Double
    var tint: RGBA
}

/// Owns the session, screens, effects, audio and HUD, and builds each frame.
final class GameScene {
    enum Screen { case title, playing, paused, initials }

    let atlas: Atlas
    let renderer: Renderer
    let audio: AudioEngine
    let input: InputManager
    let effects = Effects()
    let scores = HighScoreStore()
    weak var host: GameSceneHost?

    private(set) var screen: Screen = .title
    var displayMode: DisplayMode = .modern
    private var game: Game?
    private var time = 0.0
    private var accumulator = 0.0
    private let fixedStep = 1.0 / 120.0

    // The arena (600 x 800) sits in the middle of a fixed view; side panels hold the HUD.
    private let viewWorldHeight: Float = 860
    private let cam = SIMD2<Float>(Float(Game.width / 2), 405)
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800
    private var warp: Float = 0

    // UI state
    private var menuIndex = 0
    private var menuRects: [CGRect] = []
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var initials: [Character] = ["A", "A", "A"]
    private var initialsCursor = 0
    private var lastPlacedRank: Int?
    private var lastMouse: CGPoint?
    private var muted = false

    static let frameColour = color(0.35, 0.55, 1.0)

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    /// Points per world unit, and the arena's rectangle in view points.
    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(Game.width) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(cam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(Game.width) * s, height: CGFloat(Game.height) * s)
    }

    // MARK: Screens

    func startGame() {
        let g = Game(seed: UInt64(Date().timeIntervalSince1970))
        game = g
        screen = .playing
        effects.reset()
        fade = 0
        audio.startSong(nil, loop: false)
        handle(g.drainEvents())
        menuIndex = 0
    }

    private func returnToTitle() {
        game = nil
        screen = .title
        effects.reset()
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if screen == .playing {
            screen = .paused
            menuIndex = 0
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func cycleDisplayMode() {
        displayMode = DisplayMode(rawValue: (displayMode.rawValue + 1) % DisplayMode.allCases.count) ?? .modern
        banner = Banner(title: displayMode.title, subtitle: "Display mode", time: 0, duration: 1.6, tint: color(0.7, 0.9, 1))
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        if input.wasPressed(InputManager.K.m) { toggleMute() }
        if input.wasPressed(InputManager.K.g) { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) { host?.toggleFullscreen() }

        switch screen {
        case .title: updateTitle(dt)
        case .playing: updatePlaying(dt)
        case .paused: updatePaused(dt)
        case .initials: updateInitials(dt)
        }

        let wantWarp: Float = game?.phase == .stageClear ? 1 : 0
        warp += (wantWarp - warp) * min(1, Float(dt) * 2.5)
        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))
        input.updateFeedback(thrust: 0, fuelFraction: Float(min(1, Double(game?.lives ?? 3) / 3)), alarm: false, time: time,
                             active: screen == .playing)
        input.endFrame()
    }

    private func hoverMenu() {
        if let m = input.mousePoint, m != lastMouse {
            lastMouse = m
            if let i = menuRects.firstIndex(where: { $0.contains(m) }), i != menuIndex {
                menuIndex = i
                audio.menuMove()
            }
        }
    }

    private func titleItems() -> [String] {
        ["LAUNCH", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "QUIT"]
    }

    private func updateTitle(_ dt: Double) {
        hoverMenu()
        let m = input.menu()
        let items = titleItems()
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            if input.lastDevice == .mouse, let mp = input.mousePoint, !menuRects.isEmpty, !menuRects.contains(where: { $0.contains(mp) }) {
                audio.menuSelect()
                startGame()
                return
            }
            audio.menuSelect()
            switch menuIndex {
            case 0: startGame()
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default: host?.quitApp()
            }
        }
    }

    private func pauseItems() -> [String] {
        ["RESUME", "DISPLAY  \(displayMode.title)", "SOUND  \(muted ? "OFF" : "ON")", "ABANDON GAME"]
    }

    private func updatePaused(_ dt: Double) {
        hoverMenu()
        let m = input.menu()
        let items = pauseItems()
        if m.pause || m.back { screen = .playing; return }
        if m.up { menuIndex = (menuIndex + items.count - 1) % items.count; audio.menuMove() }
        if m.down { menuIndex = (menuIndex + 1) % items.count; audio.menuMove() }
        if m.confirm {
            audio.menuSelect()
            switch menuIndex {
            case 0: screen = .playing
            case 1: cycleDisplayMode()
            case 2: toggleMute()
            default:
                if let g = game, scores.qualifies(g.score) { beginInitials() } else { returnToTitle() }
            }
        }
    }

    private func beginInitials() {
        screen = .initials
        initials = ["A", "A", "A"]
        initialsCursor = 0
        audio.startSong(Song.title, loop: true)
    }

    private func updateInitials(_ dt: Double) {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .")
        for ch in input.typedCharacters {
            let upc = Character(ch.uppercased())
            if letters.contains(upc) && upc != " " {
                initials[initialsCursor] = upc
                initialsCursor = min(2, initialsCursor + 1)
                audio.menuMove()
            }
        }
        if input.wasPressed(InputManager.K.delete) { initialsCursor = max(0, initialsCursor - 1) }
        let m = input.menu()
        func shift(_ d: Int) {
            let i = letters.firstIndex(of: initials[initialsCursor]) ?? 0
            initials[initialsCursor] = letters[(i + d + letters.count) % letters.count]
            audio.menuMove()
        }
        if m.up { shift(1) }
        if m.down { shift(-1) }
        if m.left { initialsCursor = max(0, initialsCursor - 1) }
        if m.right { initialsCursor = min(2, initialsCursor + 1) }
        let enter = input.wasPressed(InputManager.K.enter) || input.wasPressed(InputManager.K.keypadEnter)
        if enter || (m.confirm && !input.wasPressed(InputManager.K.space)) {
            if initialsCursor < 2 && !enter && input.lastDevice.isController {
                initialsCursor += 1
                audio.menuMove()
                return
            }
            if let g = game {
                lastPlacedRank = scores.insert(HighScoreEntry(initials: String(initials), score: g.score, planet: g.stage))
            }
            audio.menuSelect()
            returnToTitle()
        }
    }

    private func updatePlaying(_ dt: Double) {
        guard let g = game else { return }
        let m = input.menu()
        if m.pause {
            screen = .paused
            menuIndex = 0
            return
        }
        let state = input.gameplay(toArenaX: { [unowned self] p in
            Double(self.cam.x) + (Double(p.x) - Double(self.viewPoints.width) / 2) / Double(self.scale)
        })
        accumulator += dt
        var steps = 0
        while accumulator >= fixedStep && steps < 12 {
            g.step(state, dt: fixedStep)
            accumulator -= fixedStep
            steps += 1
        }
        if steps == 12 { accumulator = 0 }
        handle(g.drainEvents())
        if g.cannon.alive && g.phase != .gameOver {
            effects.exhaust(at: v2(g.cannon.position) - SIMD2(0, 18), dir: SIMD2(0, -1), shipVel: .zero, amount: 0.35, dt: Float(dt))
        }
        if g.phase == .gameOver {
            gameOverTime += dt
            if gameOverTime > 4.5 {
                gameOverTime = 0
                if scores.qualifies(g.score) { beginInitials() } else { returnToTitle() }
            }
        }
    }

    // MARK: Events

    private func pan(_ p: Vec2) -> Double { (p.x - Game.width / 2) / (Game.width / 2) * 0.7 }

    private func tint(_ k: EnemyKind) -> RGBA {
        switch k {
        case .skitter: return color(1, 0.85, 0.35)
        case .raptor: return color(1, 0.35, 0.55)
        case .carrier: return color(0.35, 1, 0.7)
        case .splitter, .shard: return color(1, 0.65, 0.2)
        }
    }

    private func handle(_ events: [GameEvent]) {
        guard let g = game else { return }
        for e in events {
            switch e {
            case let .fired(p):
                audio.shot()
                effects.muzzle(at: v2(p), angle: .pi / 2, tint: color(0.5, 0.9, 1))
            case let .enemyFired(p):
                audio.enemyShot(pan: pan(p))
            case let .enemyHit(p, _):
                audio.clank(pan: pan(p))
                effects.sparks(at: v2(p), normal: SIMD2(0, -1), count: 10, tint: color(0.8, 1, 0.9), speed: 160)
            case let .enemyDestroyed(p, kind, diving):
                let size: Float = kind == .carrier ? 1.0 : (kind == .shard ? 0.4 : 0.6)
                effects.explosion(at: v2(p), size: size, tint: tint(kind), debris: kind == .carrier ? 8 : 4, gravity: 0)
                audio.explosion(big: kind == .carrier, pan: pan(p))
                if diving { input.rumble(intensity: 0.35, sharpness: 0.5) }
            case let .split(p):
                audio.split()
                effects.add(Particle(p: v2(p), v: .zero, life: 0.3, maxLife: 0.3, size0: 10, size1: 70,
                                     c0: glow(color(1, 0.65, 0.2), 2), c1: glow(color(1, 0.65, 0.2), 0), sprite: Effects.S.ring))
            case let .dive(p):
                audio.dive(pan: pan(p))
            case .capsuleDropped:
                audio.capsuleDrop()
            case let .capsuleCollected(kind):
                audio.capsule()
                banner = Banner(title: kind == .twin ? "TWIN CANNONS" : "DEFLECTOR SHIELD", subtitle: "", time: 0, duration: 1.6,
                                tint: kind == .twin ? color(1, 0.7, 0.25) : color(0.35, 0.85, 1))
                input.rumble(intensity: 0.5, sharpness: 0.6, duration: 0.1)
            case let .shieldHit(p):
                audio.shieldHit()
                effects.sparks(at: v2(p), normal: SIMD2(0, 1), count: 16, tint: color(0.4, 0.9, 1), speed: 220)
            case let .cannonDestroyed(p):
                effects.explosion(at: v2(p), size: 1.4, tint: color(0.5, 0.85, 1), debris: 14, gravity: 0)
                effects.screenFlash = color(1, 0.6, 0.3) * 0.5
                audio.explosion(big: true, pan: pan(p))
                input.rumble(intensity: 1, sharpness: 0.3, duration: 0.6)
            case let .stageStarted(n, challenge):
                audio.startSong(Song.stageStart, loop: false)
                banner = Banner(title: challenge ? "CHALLENGE STAGE" : "STAGE \(n)",
                                subtitle: challenge ? "They will not fire. Hit as many as you can." : (n == 1 ? "Here they come" : ""),
                                time: 0, duration: 2.4, tint: challenge ? color(1, 0.85, 0.35) : Self.frameColour)
            case let .stageCleared(_, hits, bonus):
                if g.isChallenge {
                    banner = Banner(title: hits == 40 ? "PERFECT!" : "HITS  \(hits) / 40", subtitle: "Bonus \(bonus)", time: 0, duration: 2.6,
                                    tint: color(1, 0.85, 0.35))
                }
            case .extraLife:
                audio.extraLife()
                banner = Banner(title: "EXTRA SHIP", subtitle: "", time: 0, duration: 2, tint: color(0.5, 1, 0.6))
            case .gameOver:
                audio.startSong(Song.gameOver, loop: false)
                gameOverTime = 0
            case let .scored(p, pts):
                if pts >= 150 { effects.score(pts, at: v2(p) + SIMD2(0, 18)) }
            }
        }
    }

    // MARK: Frame building

    func buildFrame(_ frame: FrameData) {
        frame.reset()
        let aspect = Float(viewPoints.width / max(1, viewPoints.height))
        let viewH = viewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        if effects.shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * effects.shake * 0.6 }
        let c = cam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        if let g = game, screen != .title { drawWorld(g, into: &world) } else { drawTitleFormation(into: &world) }
        effects.draw(into: &world)
        effects.drawTexts(into: &world)

        switch screen {
        case .title: drawTitle(into: &hud, W: W, H: H)
        case .playing: if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
        case .paused:
            if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
            drawMenuPanel(title: "PAUSED", items: pauseItems(), into: &hud, W: W, H: H)
        case .initials: drawInitials(into: &hud, W: W, H: H)
        }
        if input.lastDevice == .mouse, let m = input.mousePoint {
            hud.sprite("reticle", x: Float(m.x), y: Float(m.y), w: 20, h: 20, color: glow(color(0.7, 0.85, 1), 0.9))
        }
        frame.world = world.items
        frame.hud = hud.items
        frame.composite.a = SIMD4(Float(displayMode.rawValue), displayMode == .crt ? 1.0 : 0.85, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), 40 + 900 * warp, viewH / max(1, pixelHeight), 2.3)
        let alert: Float = (game?.lives ?? 3) == 0 && screen == .playing ? 0.3 : 0
        u.level = SIMD4(Float(Game.width), Float(Game.height), warp, alert)
        u.rockA = color(0.35, 0.12, 0.55)
        u.rockB = color(0.08, 0.3, 0.55)
        u.rockC = color(0.85, 0.5, 0.35)
        u.edge = Self.frameColour
        u.skyTop = color(0.0, 0.0, 0.03)
        u.skyBottom = color(0.03, 0.02, 0.08)
        u.cave = color(0.03, 0.035, 0.06)
        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.suffix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: World drawing

    private func spriteName(_ kind: EnemyKind, health: Int) -> (String, String, Float) {
        switch kind {
        case .skitter: return ("skitter", "skitterGlow", 30)
        case .raptor: return ("raptor", "raptorGlow", 34)
        case .carrier: return (health < 2 ? "carrierHurt" : "carrier", "carrierGlow", 44)
        case .splitter: return ("splitter", "splitterGlow", 34)
        case .shard: return ("shard", "splitterGlow", 18)
        }
    }

    private func drawEnemy(_ kind: EnemyKind, damaged: Bool, at p: SIMD2<Float>, rotation: Float, flap: Float, flash: Float,
                           into b: inout SpriteBatch) {
        let (name, glowName, size) = spriteName(kind, health: damaged ? 1 : 2)
        // Wing-beat: a subtle width pulse sells the "alive" feel without frames.
        let w = size * (1 + 0.06 * flap)
        b.sprite(name, x: p.x, y: p.y, w: w, h: size, rotation: rotation)
        b.sprite(glowName, x: p.x, y: p.y, w: w, h: size, rotation: rotation, color: glow(tint(kind), 1.5))
        if flash > 0 { b.sprite(name, x: p.x, y: p.y, w: w, h: size, rotation: rotation, color: glow(color(1, 1, 1), flash * 6)) }
    }

    private func drawWorld(_ g: Game, into b: inout SpriteBatch) {
        let t = Float(time)
        for e in g.enemies where e.alive {
            if case .waiting = e.mode { continue }
            let flap = sinf(t * 9 + Float(e.col) * 0.7)
            drawEnemy(e.kind, damaged: e.health < 2, at: v2(e.position), rotation: Float(e.heading) - .pi / 2, flap: flap,
                      flash: Float(e.flash), into: &b)
        }
        for c in g.capsules {
            let p = v2(c.position)
            b.sprite("dot", x: p.x, y: p.y, w: 46, h: 46, color: glow(c.kind == .twin ? color(1, 0.7, 0.25) : color(0.35, 0.85, 1), 0.6))
            b.sprite(c.kind == .twin ? "capsuleTwin" : "capsuleShield", x: p.x, y: p.y, w: 24, h: 24, rotation: t * 1.5)
        }
        for bolt in g.enemyBolts {
            let p = v2(bolt.position)
            let flick = 0.75 + 0.25 * sinf(t * 40 + p.x)
            b.sprite("dot", x: p.x, y: p.y, w: 14, h: 14, color: glow(color(1, 0.35, 0.25), 2.2 * flick))
            b.sprite("dot", x: p.x, y: p.y, w: 5, h: 5, color: glow(color(1, 1, 0.9), 2))
        }
        for bolt in g.bolts {
            let p = v2(bolt.position)
            b.segment("bolt", from: p - SIMD2(0, 16), to: p + SIMD2(0, 6), thickness: 6, color: glow(color(0.55, 0.95, 1), 3))
            b.sprite("dot", x: p.x, y: p.y, w: 12, h: 12, color: glow(color(0.5, 0.9, 1), 0.6))
        }
        if g.cannon.alive {
            let p = v2(g.cannon.position)
            let tilt = Float(-g.cannon.vx / 460) * 0.18
            b.sprite("lancer", x: p.x, y: p.y, w: 44, h: 44, rotation: tilt)
            b.sprite("lancerGlow", x: p.x, y: p.y, w: 44, h: 44, rotation: tilt, color: glow(color(0.5, 0.85, 1), 1.6))
            if g.cannon.twinTime > 0 {
                for s: Float in [-1, 1] {
                    b.sprite("dot", x: p.x + s * 11, y: p.y + 20, w: 10, h: 10, color: glow(color(1, 0.7, 0.25), 1.4))
                }
            }
            if g.cannon.shieldTime > 0 {
                let blink: Float = g.cannon.shieldTime < 3 && Int(time * 8) % 2 == 0 ? 0.3 : 1
                b.sprite("shieldBubble", x: p.x, y: p.y, w: 64, h: 64, rotation: t, color: glow(color(0.35, 0.85, 1), 0.9 * blink))
            }
        }
    }

    /// The title screen shows a slice of the formation breathing behind the menu.
    private func drawTitleFormation(into b: inout SpriteBatch) {
        let t = Float(time)
        let spread = 1 + 0.09 * sinf(t * 1.7)
        let rows: [(EnemyKind, [Int])] = [(.carrier, [3, 4, 5, 6]), (.raptor, Array(1...8)), (.skitter, Array(0...9))]
        for (r, row) in rows.enumerated() {
            for col in row.1 {
                let x = 300 + (Float(col) - 4.5) * 50 * spread
                let y = 560 - Float(r) * 46
                drawEnemy(row.0, damaged: false, at: SIMD2(x, y), rotation: 0, flap: sinf(t * 9 + Float(col)), flash: 0, into: &b)
            }
        }
    }

    // MARK: HUD

    private func drawHUD(_ g: Game, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        let label = color(0.6, 0.68, 0.85)
        let bright = color(0.95, 0.97, 1)
        let hi = max(g.score, scores.entries.first?.score ?? 0)

        h.text("SCORE", x: leftX, y: H - 80 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        h.glowText(String(format: "%07d", g.score), x: leftX, y: H - 118 * s, size: 34 * s, style: .mono, color: bright, glowStrength: 0.3)
        h.text("HIGH SCORE", x: leftX, y: H - 180 * s, size: 15 * s, style: .body, align: .center, color: color(1, 0.45, 0.4), tracking: 3 * s)
        h.glowText(String(format: "%07d", hi), x: leftX, y: H - 218 * s, size: 30 * s, style: .mono, color: bright * 0.85, glowStrength: 0.2)
        // Accuracy
        let ratio = g.shotsFired > 0 ? Double(g.hits) / Double(g.shotsFired) * 100 : 0
        h.text("HIT RATIO", x: leftX, y: H - 290 * s, size: 13 * s, style: .body, align: .center, color: label, tracking: 2 * s)
        h.text(String(format: "%.0f%%", ratio), x: leftX, y: H - 316 * s, size: 20 * s, style: .mono, align: .center, color: bright * 0.8)

        h.text(g.isChallenge ? "CHALLENGE" : "STAGE", x: rightX, y: H - 80 * s, size: 15 * s, style: .body, align: .center,
               color: label, tracking: 3 * s)
        h.glowText("\(g.stage)", x: rightX, y: H - 126 * s, size: 44 * s, style: .display, color: Self.frameColour, glowStrength: 0.5)
        // Stage badges: one chevron per stage, a big one every fifth
        let fives = g.stage / 5, ones = g.stage % 5
        var bx = rightX - Float(fives + ones - 1) * 9 * s
        for k in 0..<(fives + ones) {
            let big = k < fives
            let size: Float = big ? 20 : 13
            h.sprite("shard", x: bx, y: H - 166 * s, w: size * s, h: size * s, rotation: .pi, color: big ? color(1, 0.8, 0.3) : color(1, 0.5, 0.3))
            bx += 18 * s
        }
        h.text("SHIPS", x: rightX, y: H - 220 * s, size: 15 * s, style: .body, align: .center, color: label, tracking: 3 * s)
        for i in 0..<min(g.lives, 6) {
            h.sprite("lancer", x: rightX + (Float(i) - Float(min(g.lives, 6) - 1) / 2) * 34 * s, y: H - 252 * s, w: 30 * s, h: 30 * s)
        }
        if g.cannon.twinTime > 0 {
            h.text(String(format: "TWIN  %.0f", ceil(g.cannon.twinTime)), x: rightX, y: H - 310 * s, size: 15 * s, style: .mono,
                   align: .center, color: color(1, 0.7, 0.25))
        }
        if g.cannon.shieldTime > 0 {
            h.text(String(format: "SHIELD  %.0f", ceil(g.cannon.shieldTime)), x: rightX, y: H - 336 * s, size: 15 * s, style: .mono,
                   align: .center, color: color(0.35, 0.85, 1))
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if g.phase == .gameOver {
            let al = Float(min(1, g.phaseTime))
            h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: color(1, 0.35, 0.3) * al, glowStrength: 0.8,
                       tracking: 8 * s)
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.42
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s, style: .display, color: bn.tint * a, glowStrength: 0.5, tracking: 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 40 * s, size: 18 * s, style: .body, align: .center, color: color(0.85, 0.9, 1) * a,
                   tracking: 1 * s)
        }
    }

    // MARK: Menus

    private func drawMenuPanel(title: String, items: [String], into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.55))
        h.glowText(title, x: W / 2, y: H * 0.62, size: 56 * s, style: .display, color: color(0.85, 0.9, 1), glowStrength: 0.5,
                   tracking: 10 * s)
        drawMenuItems(items, into: &h, W: W, topY: H * 0.5, s: s)
    }

    private func drawMenuItems(_ items: [String], into h: inout SpriteBatch, W: Float, topY: Float, s: Float) {
        menuRects = []
        for (i, item) in items.enumerated() {
            let y = topY - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: 23 * s, style: .display, tracking: 3 * s)
            menuRects.append(CGRect(x: CGFloat(W / 2 - tw / 2 - 30 * s), y: CGFloat(y - 12 * s), width: CGFloat(tw + 60 * s),
                                    height: CGFloat(38 * s)))
            if sel {
                let pulse = 0.75 + 0.25 * sinf(Float(time) * 6)
                h.segment("vignetteBar", from: SIMD2(W / 2 - tw / 2 - 60 * s, y + 9 * s), to: SIMD2(W / 2 + tw / 2 + 60 * s, y + 9 * s),
                          thickness: 32 * s, color: glow(color(0.3, 0.45, 1), 0.4 * pulse))
                h.text("›", x: W / 2 - tw / 2 - 24 * s, y: y, size: 23 * s, style: .display, align: .center, color: color(0.6, 0.75, 1))
            }
            h.text(item, x: W / 2, y: y, size: 23 * s, style: .display, align: .center,
                   color: sel ? color(1, 1, 1) : color(0.58, 0.62, 0.74), tracking: 3 * s)
        }
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        let a = arenaRect
        let logoW = min(W * 0.62, 880 * s), logoH = logoW * 260 / 1200
        let ly = H * 0.86
        h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.6, 0.3, 1), 0.2))
        h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)

        drawMenuItems(titleItems(), into: &h, W: W, topY: H * 0.33, s: s)

        // Side panels: points table on the left, controls / scores on the right
        let leftX = Float(a.minX) / 2, rightX = (Float(a.maxX) + W) / 2
        h.text("SCORING", x: leftX, y: H * 0.66, size: 17 * s, style: .display, align: .center, color: color(1, 0.8, 0.35), tracking: 4 * s)
        h.text("FORMATION  /  DIVING", x: leftX, y: H * 0.66 - 24 * s, size: 12 * s, style: .body, align: .center,
               color: color(0.6, 0.66, 0.8), tracking: 1.5 * s)
        let table: [(EnemyKind, String)] = [(.skitter, "50 / 100"), (.raptor, "80 / 160"), (.splitter, "100 / 200"), (.carrier, "150 / 400")]
        for (i, row) in table.enumerated() {
            let y = H * 0.66 - 70 * s - Float(i) * 54 * s
            let (name, glowName, size) = spriteName(row.0, health: 2)
            h.sprite(name, x: leftX - 70 * s, y: y + 6 * s, w: size * 1.1 * s, h: size * 1.1 * s)
            h.sprite(glowName, x: leftX - 70 * s, y: y + 6 * s, w: size * 1.1 * s, h: size * 1.1 * s, color: glow(tint(row.0), 1.4))
            h.text(row.1, x: leftX + 30 * s, y: y, size: 17 * s, style: .mono, align: .center, color: color(0.9, 0.93, 1))
        }
        h.text("Carriers take two hits and may drop salvage:", x: leftX, y: H * 0.66 - 300 * s, size: 12 * s, style: .body,
               align: .center, color: color(0.7, 0.75, 0.88))
        h.text("T  twin cannons      S  deflector shield", x: leftX, y: H * 0.66 - 320 * s, size: 12 * s, style: .body,
               align: .center, color: color(0.7, 0.75, 0.88))

        if Int(time / 8) % 2 == 1 {
            h.text("TOP SCORES", x: rightX, y: H * 0.66, size: 17 * s, style: .display, align: .center, color: color(1, 0.8, 0.35),
                   tracking: 4 * s)
            for (i, e) in scores.entries.prefix(8).enumerated() {
                let y = H * 0.66 - 34 * s - Float(i) * 26 * s
                let c = (lastPlacedRank == i) ? color(1, 0.9, 0.4) : color(0.82, 0.86, 0.96)
                h.text("\(i + 1). \(e.initials)", x: rightX - 100 * s, y: y, size: 16 * s, style: .mono, color: c)
                h.text("\(e.score)", x: rightX + 100 * s, y: y, size: 16 * s, style: .mono, align: .right, color: c)
            }
        } else {
            drawControls(into: &h, x: rightX, y: H * 0.66, s: s)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: W / 2, y: 22 * s, size: 13 * s, style: .body,
               align: .center, color: color(0.5, 0.52, 0.64), tracking: 1 * s)
    }

    private func drawControls(into h: inout SpriteBatch, x: Float, y: Float, s: Float) {
        let rows: [(String, String)]
        let heading: String
        switch input.lastDevice {
        case .playstation: heading = "DUALSENSE"; rows = [("Move", "Left stick / D-pad"), ("Fire", "✕  □  R2  R1"), ("Pause", "Options")]
        case .xbox: heading = "XBOX"; rows = [("Move", "Left stick / D-pad"), ("Fire", "A  X  RT  RB"), ("Pause", "Menu")]
        case .gamepad: heading = "CONTROLLER"; rows = [("Move", "Left stick"), ("Fire", "A or right trigger"), ("Pause", "Menu")]
        case .mouse: heading = "MOUSE / TRACKPAD"; rows = [("Move", "Cannon follows pointer"), ("Fire", "Click"), ("Pause", "Esc")]
        case .keyboard: heading = "KEYBOARD"; rows = [("Move", "← →  or  A D"), ("Fire", "Space / Z / Return"), ("Pause", "Esc / P")]
        }
        h.text(heading, x: x, y: y, size: 17 * s, style: .display, align: .center, color: color(0.5, 0.7, 1), tracking: 4 * s)
        for (i, r) in rows.enumerated() {
            let yy = y - 34 * s - Float(i) * 46 * s
            h.text(r.0.uppercased(), x: x, y: yy, size: 13 * s, style: .body, align: .center, color: color(0.6, 0.66, 0.8), tracking: 2 * s)
            h.text(r.1, x: x, y: yy - 20 * s, size: 16 * s, style: .body, align: .center, color: color(0.92, 0.95, 1))
        }
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = max(0.65, min(1.6, H / 900))
        h.rect(x: 0, y: 0, w: W, h: H, color: RGBA(0, 0, 0, 0.5))
        h.glowText("NEW HIGH SCORE", x: W / 2, y: H * 0.68, size: 50 * s, style: .display, color: color(1, 0.85, 0.35),
                   glowStrength: 0.6, tracking: 8 * s)
        h.text("\(game?.score ?? 0)", x: W / 2, y: H * 0.6, size: 34 * s, style: .mono, align: .center, color: color(1, 1, 1))
        for i in 0..<3 {
            let x = W / 2 + Float(i - 1) * 80 * s
            let sel = i == initialsCursor
            let pulse: Float = sel ? 0.7 + 0.3 * sinf(Float(time) * 8) : 0.4
            h.rect(x: x - 30 * s, y: H * 0.42 - 14 * s, w: 60 * s, h: 4 * s, color: glow(color(0.4, 0.6, 1), 1.5 * pulse))
            h.glowText(String(initials[i]), x: x, y: H * 0.42, size: 64 * s, style: .display, color: sel ? color(1, 1, 1) : color(0.7, 0.75, 0.9),
                       glowStrength: sel ? 0.5 : 0.1)
        }
        h.text("Type your initials, or use ↑ ↓ ← →.  Return to save.", x: W / 2, y: H * 0.3, size: 18 * s, style: .body,
               align: .center, color: color(0.75, 0.8, 0.92))
    }

    // MARK: Screenshot harness hooks

    var currentGame: Game? { game }

    func debugPump(input state: InputState, seconds: Double) {
        guard let g = game else { return }
        var t = 0.0
        while t < seconds {
            g.step(state, dt: fixedStep)
            handle(g.drainEvents())
            effects.update(dt: Float(fixedStep))
            if g.cannon.alive {
                effects.exhaust(at: v2(g.cannon.position) - SIMD2(0, 18), dir: SIMD2(0, -1), shipVel: .zero, amount: 0.35, dt: Float(fixedStep))
            }
            time += fixedStep
            t += fixedStep
        }
        fade = 1
    }

    func debugSetScreen(_ s: Screen) { screen = s }
    func debugSetView(_ size: CGSize, pixelHeight: CGFloat) {
        viewPoints = size
        self.pixelHeight = Float(pixelHeight)
    }
    func debugAdvanceTitle(_ seconds: Double) {
        var t = 0.0
        while t < seconds { update(dt: 1.0 / 60, viewPoints: viewPoints, pixelHeight: CGFloat(pixelHeight)); t += 1.0 / 60 }
    }
}

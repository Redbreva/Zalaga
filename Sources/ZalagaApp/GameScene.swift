import AppKit
import simd
import ZalagaCore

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

    // Unified 4:3 playfield (1066.67 x 800) across Modern HD, Arcade CRT, and BBC Micro modes.
    private let viewWorldHeight: Float = 860
    private let minWorldWidth: Float = 1100
    private let bbcArenaWidth: Float = Float(Game.height * 4.0 / 3.0)
    private var viewPoints = CGSize(width: 1440, height: 900)
    private var pixelHeight: Float = 1800
    private var warp: Float = 0
    private var starScroll: Double = 0

    private var isRetro: Bool { displayMode != .modern }
    private var activeArenaWidth: Float { bbcArenaWidth }
    private var worldXScale: Float { bbcArenaWidth / Float(Game.width) }
    private var activeCam: SIMD2<Float> { SIMD2(bbcArenaWidth / 2, 405) }
    private func wx(_ x: Float) -> Float { x * worldXScale }
    private func wp(_ p: Vec2) -> SIMD2<Float> { SIMD2(Float(p.x) * worldXScale, Float(p.y)) }
    private func wRot(_ heading: Double, inFormation: Bool) -> Float {
        guard !inFormation else { return 0 }
        let dx = cos(heading) * Double(worldXScale)
        let dy = sin(heading)
        let raw = Float(atan2(dy, dx)) - .pi / 2
        guard isRetro else { return raw }
        let step = Float.pi / 8
        return (raw / step).rounded() * step
    }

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

    private var effectiveViewWorldHeight: Float {
        let aspect = Float(max(1, viewPoints.width) / max(1, viewPoints.height))
        let minW = viewWorldHeight * 4.0 / 3.0 + 40
        return max(viewWorldHeight, minW / max(0.2, aspect))
    }

    /// Points per world unit, and the arena's rectangle in view points.
    private var scale: Float { Float(viewPoints.height) / effectiveViewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(activeArenaWidth) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(activeCam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(activeArenaWidth) * s, height: CGFloat(Game.height) * s)
    }

    // MARK: Screens

    func startGame() {
        let g = Game(seed: UInt64(Date().timeIntervalSince1970))
        game = g
        screen = .playing
        effects.reset()
        fade = 0
        audio.tractorOn = false
        audio.startSong(nil, loop: false)
        handle(g.drainEvents())
        menuIndex = 0
    }

    private func returnToTitle() {
        game = nil
        screen = .title
        effects.reset()
        audio.tractorOn = false
        audio.startSong(Song.title, loop: true)
        menuIndex = 0
        fade = 0
    }

    func pauseIfPlaying() {
        if screen == .playing {
            screen = .paused
            menuIndex = 0
            audio.tractorOn = false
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
        let scrollSpd: Double = displayMode == .modern ? (40 + 900 * Double(warp)) : (40 + 100 * Double(warp))
        starScroll += dt * scrollSpd
        if var b = banner {
            b.time += dt
            banner = b.time < b.duration ? b : nil
        }
        effects.update(dt: Float(dt))
        input.updateFeedback(fuelFraction: Float(min(1, Double(game?.lives ?? 3) / 3)), alarm: false, time: time,
                             active: screen == .playing && game?.phase != .gameOver)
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
            audio.tractorOn = false
            return
        }
        let a = arenaRect
        let state = input.gameplay(toArenaX: { p in
            Double((p.x - a.minX) / max(1, a.width)) * Game.width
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
        audio.tractorOn = g.phase == .playing && g.enemies.contains { $0.alive && $0.isBeaming }
        if displayMode == .modern && g.cannon.alive && g.phase != .gameOver {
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
        case .skitter: return color(0.30, 0.68, 1.0)
        case .raptor: return color(1.0, 0.25, 0.35)
        case .carrier: return color(0.45, 0.60, 1.0)
        case .splitter, .shard: return color(0.30, 0.92, 1.0)
        }
    }

    private func handle(_ events: [GameEvent]) {
        guard let g = game else { return }
        let retro = displayMode != .modern
        for e in events {
            switch e {
            case let .fired(p):
                audio.shot()
                if !retro {
                    effects.muzzle(at: v2(p), angle: .pi / 2, tint: color(0.5, 0.9, 1))
                }
            case let .enemyFired(p):
                audio.enemyShot(pan: pan(p))
            case let .enemyHit(p, _):
                audio.clank(pan: pan(p))
                if retro {
                    effects.retroSparks(at: v2(p), count: 8)
                } else {
                    effects.sparks(at: v2(p), normal: SIMD2(0, -1), count: 10, tint: color(0.8, 1, 0.9), speed: 160)
                }
            case let .enemyDestroyed(p, kind, diving):
                let size: Float = kind == .carrier ? 1.0 : (kind == .shard ? 0.4 : 0.6)
                if retro {
                    effects.retroExplosion(at: v2(p), size: size)
                } else {
                    effects.explosion(at: v2(p), size: size, tint: tint(kind), debris: kind == .carrier ? 8 : 4, gravity: 0)
                }
                audio.explosion(big: kind == .carrier, pan: pan(p))
                if diving { input.rumble(intensity: 0.35, sharpness: 0.5) }
            case let .split(p):
                audio.split()
                if retro {
                    effects.retroSparks(at: v2(p), count: 12)
                } else {
                    effects.add(Particle(p: v2(p), v: .zero, life: 0.3, maxLife: 0.3, size0: 10, size1: 70,
                                         c0: glow(color(1, 0.65, 0.2), 2), c1: glow(color(1, 0.65, 0.2), 0), sprite: Effects.S.ring))
                }
            case let .dive(p):
                audio.dive(pan: pan(p))
            case .tractorBeam:
                break
            case .buddyBoxed:
                audio.capsule()
                banner = Banner(title: "BUDDY BOXED!", subtitle: isRetro ? "DUAL SHIP" : "DUAL STARFIGHTER",
                                time: 0, duration: 2.0, tint: color(0.3, 0.95, 1))
                input.rumble(intensity: 0.5, sharpness: 0.6, duration: 0.12)
            case let .dualShipHit(p):
                if retro {
                    effects.retroExplosion(at: v2(p), size: 1.0)
                } else {
                    effects.explosion(at: v2(p), size: 1.0, tint: color(0.5, 0.85, 1), debris: 10, gravity: 0)
                }
                audio.explosion(big: true, pan: pan(p))
                input.rumble(intensity: 0.7, sharpness: 0.4, duration: 0.35)
            case .capsuleDropped:
                audio.capsuleDrop()
            case let .capsuleCollected(kind):
                audio.capsule()
                banner = Banner(title: kind == .twin ? "TWIN CANNONS" : "DEFLECTOR SHIELD", subtitle: "", time: 0, duration: 1.6,
                                tint: kind == .twin ? color(1, 0.7, 0.25) : color(0.35, 0.85, 1))
                input.rumble(intensity: 0.5, sharpness: 0.6, duration: 0.1)
            case let .shieldHit(p):
                audio.shieldHit()
                if retro {
                    effects.retroSparks(at: v2(p), count: 12)
                } else {
                    effects.sparks(at: v2(p), normal: SIMD2(0, 1), count: 16, tint: color(0.4, 0.9, 1), speed: 220)
                }
            case let .cannonDestroyed(p):
                if retro {
                    effects.retroExplosion(at: v2(p), size: 1.3)
                } else {
                    effects.explosion(at: v2(p), size: 1.4, tint: color(0.5, 0.85, 1), debris: 14, gravity: 0)
                    effects.screenFlash = color(1, 0.6, 0.3) * 0.5
                }
                audio.explosion(big: true, pan: pan(p))
                input.rumble(intensity: 1, sharpness: 0.3, duration: 0.6)
            case let .stageStarted(n, challenge):
                audio.startSong(Song.stageStart, loop: false)
                let sub = challenge ? "They will not fire. Hit as many as you can."
                                    : (isRetro ? "Player One Ready" : (n == 1 ? "Here they come" : ""))
                banner = Banner(title: challenge ? "CHALLENGE STAGE" : "STAGE \(n)",
                                subtitle: sub, time: 0, duration: 2.4,
                                tint: isRetro ? color(0.25, 0.95, 1) : (challenge ? color(1, 0.85, 0.35) : Self.frameColour))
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
        let viewH = effectiveViewWorldHeight, viewW = viewH * aspect
        var shakeOff = SIMD2<Float>(0, 0)
        if effects.shake > 0 { shakeOff = SIMD2(effects.r(-1, 1), effects.r(-1, 1)) * effects.shake * 0.6 }
        let c = activeCam + shakeOff
        frame.worldXform = SIMD4(c.x, c.y, 2 / viewW, 2 / viewH)
        let W = Float(viewPoints.width), H = Float(viewPoints.height)
        frame.hudXform = SIMD4(W / 2, H / 2, 2 / W, 2 / H)
        frame.terrain = backdropUniforms(cam: c, viewW: viewW, viewH: viewH)

        var world = SpriteBatch(atlas: atlas)
        var hud = SpriteBatch(atlas: atlas)
        if let g = game, screen != .title { drawWorld(g, into: &world) } else { drawTitleFormation(into: &world) }
        effects.draw(into: &world, xScale: worldXScale)
        effects.drawTexts(into: &world, xScale: worldXScale)

        switch screen {
        case .title:
            if isRetro { drawBBCTitle(into: &hud, W: W, H: H) } else { drawTitle(into: &hud, W: W, H: H) }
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
        let bloomAmt: Float = displayMode == .modern ? 0.85 : (displayMode == .crt ? 0.25 : 0.0)
        frame.composite.a = SIMD4(Float(displayMode.rawValue), bloomAmt, Float(time), fade)
        frame.composite.flash = effects.screenFlash
    }

    private func backdropUniforms(cam c: SIMD2<Float>, viewW: Float, viewH: Float) -> TerrainUniforms {
        var u = TerrainUniforms()
        u.cam = SIMD4(c.x, c.y, viewW, viewH)
        u.params = SIMD4(Float(time), Float(starScroll), viewH / max(1, pixelHeight), 2.3)
        let alert: Float = (game?.lives ?? 3) == 0 && screen == .playing ? 0.3 : 0
        u.level = SIMD4(activeArenaWidth, Float(Game.height), warp, alert)
        u.rockA = color(0.35, 0.12, 0.55)
        u.rockB = color(0.08, 0.3, 0.55)
        u.rockC = color(0.85, 0.5, 0.35)
        u.edge = Self.frameColour
        u.skyTop = color(0.0, 0.0, 0.03)
        u.skyBottom = color(0.03, 0.02, 0.08)
        u.cave = color(0.03, 0.035, 0.06)
        u.planet.x = isRetro ? 1 : 0
        u.planet.y = isRetro ? 1 : 0
        var lights: [(SIMD4<Float>, SIMD4<Float>)] = []
        for l in effects.lights {
            let k = l.life / l.maxLife
            lights.append((SIMD4(l.p.x, l.p.y, l.radius, l.intensity * k * k), l.color))
        }
        for (i, l) in lights.suffix(6).enumerated() { u.setLight(i, pos: l.0, col: l.1) }
        return u
    }

    // MARK: World drawing

    private func spriteName(_ kind: EnemyKind, health: Int, animFrame: Int = 0) -> (String, Float, Float) {
        let retro = isRetro
        func art(_ name: String, animated: Bool = false) -> String {
            guard retro else { return name }
            let base = "retro" + name.prefix(1).uppercased() + name.dropFirst()
            return animated ? "\(base)\(animFrame)" : base
        }
        switch kind {
        case .skitter: return (art("skitter", animated: true), retro ? 48 : 54, retro ? 36 : 54)
        case .raptor: return (art("raptor", animated: true), retro ? 50 : 58, retro ? 38 : 58)
        case .carrier: return (art(health < 2 ? "carrierHurt" : "carrier", animated: true), retro ? 64 : 74, retro ? 48 : 74)
        case .splitter: return (art("splitter"), retro ? 50 : 56, retro ? 38 : 56)
        case .shard: return (art("shard"), retro ? 24 : 26, retro ? 24 : 26)
        }
    }

    private func drawEnemy(_ kind: EnemyKind, damaged: Bool, at p: SIMD2<Float>, rotation: Float, flap: Float, animFrame: Int,
                           flash: Float, into b: inout SpriteBatch) {
        let (name, wSize, hSize) = spriteName(kind, health: damaged ? 1 : 2, animFrame: animFrame)
        let w = isRetro ? wSize : wSize * (1 + 0.05 * flap)
        if !isRetro {
            b.sprite("dot", x: p.x, y: p.y, w: w * 1.4, h: hSize * 1.4, color: glow(tint(kind), 0.18))
        }
        b.sprite(name, x: p.x, y: p.y, w: w, h: hSize, rotation: rotation)
        if flash > 0 { b.sprite(name, x: p.x, y: p.y, w: w, h: hSize, rotation: rotation, color: glow(color(1, 1, 1), flash * 6)) }
    }

    private func drawTractorBeam(origin: SIMD2<Float>, elapsed: Float, into b: inout SpriteBatch) {
        let maxDrop = min(Float(235), origin.y - 42)
        guard maxDrop > 20 else { return }
        let extend = min(Float(1), elapsed / 0.35)
        let beamH = maxDrop * extend
        let retro = isRetro
        let bars = 16
        let stepH = beamH / Float(bars)
        let phase = Int(Float(time) * 14)
        let beamColors = [
            color(0.16, 0.96, 1.0),
            color(0.22, 0.50, 1.0),
            color(1.0, 0.24, 0.94),
            color(1.0, 0.94, 0.18)
        ]
        for k in 0..<bars {
            let f = Float(k) / Float(bars - 1)
            let halfW: Float = 14 + f * 42
            let y = origin.y - (Float(k) + 1) * stepH
            if retro {
                let c = beamColors[(phase + k) % beamColors.count]
                b.rect(x: origin.x - halfW, y: y + 1.5, w: halfW * 2, h: max(2.5, stepH * 0.55), color: c)
            } else {
                let c = k % 2 == 0 ? color(0.3, 0.9, 1) : color(0.75, 0.35, 1)
                let pulse: Float = 0.55 + 0.45 * sinf(Float(time) * 16 - Float(k) * 0.6)
                b.rect(x: origin.x - halfW, y: y + 1, w: halfW * 2, h: max(3, stepH * 0.65), color: glow(c, 0.9 * pulse))
            }
        }
    }

    private func drawWorld(_ g: Game, into b: inout SpriteBatch) {
        let t = Float(time)
        let retro = isRetro
        for e in g.enemies where e.alive {
            if case .waiting = e.mode { continue }
            if case let .beaming(bt) = e.mode {
                drawTractorBeam(origin: wp(e.position) - SIMD2(0, 18), elapsed: Float(bt), into: &b)
            }
            let flap = sinf(t * 9 + Float(e.col) * 0.7)
            let anim = Int(t * 3.5 + Float(max(0, e.col)) * 0.25) % 2
            drawEnemy(e.kind, damaged: e.health < 2, at: wp(e.position), rotation: wRot(e.heading, inFormation: e.inFormation || e.isBeaming),
                      flap: flap, animFrame: anim, flash: Float(e.flash), into: &b)
        }
        for c in g.capsules {
            let p = wp(c.position)
            if !retro {
                b.sprite("dot", x: p.x, y: p.y, w: 50, h: 50, color: glow(c.kind == .twin ? color(1, 0.7, 0.25) : color(0.35, 0.85, 1), 0.6))
            }
            let capSprite = retro ? (c.kind == .twin ? "retroCapsuleTwin" : "retroCapsuleShield") : (c.kind == .twin ? "capsuleTwin" : "capsuleShield")
            b.sprite(capSprite, x: p.x, y: p.y, w: 32, h: retro ? 24 : 32, rotation: retro ? 0 : t * 1.5)
        }
        for bolt in g.enemyBolts {
            let p = wp(bolt.position)
            if retro {
                b.rect(x: p.x - 3, y: p.y - 5.5, w: 6, h: 11, color: color(1, 0.94, 0.25))
                b.rect(x: p.x - 1.5, y: p.y - 3, w: 3, h: 6, color: color(1, 1, 1))
            } else {
                let flick = 0.75 + 0.25 * sinf(t * 40 + p.x)
                b.sprite("dot", x: p.x, y: p.y, w: 14, h: 14, color: glow(color(1, 0.35, 0.25), 2.2 * flick))
                b.sprite("dot", x: p.x, y: p.y, w: 5, h: 5, color: glow(color(1, 1, 0.9), 2))
            }
        }
        for bolt in g.bolts {
            let p = wp(bolt.position)
            if retro {
                b.rect(x: p.x - 3, y: p.y - 7, w: 6, h: 14, color: color(1, 0.22, 0.94))
                b.rect(x: p.x - 1.2, y: p.y - 5, w: 2.4, h: 10, color: color(1, 1, 1))
            } else {
                b.segment("bolt", from: p - SIMD2(0, 16), to: p + SIMD2(0, 6), thickness: 6, color: glow(color(0.55, 0.95, 1), 3))
                b.sprite("dot", x: p.x, y: p.y, w: 12, h: 12, color: glow(color(0.5, 0.9, 1), 0.6))
            }
        }
        if g.cannon.alive {
            let blinkSkip = g.cannon.invulnTime > 0 && Int(t * 16) % 2 == 1
            let p = wp(g.cannon.position)
            let tilt = retro ? Float(0) : Float(-g.cannon.vx / 460) * 0.14
            if !blinkSkip {
                if g.cannon.dualShip {
                    let sep: Float = retro ? 26 : 28
                    let sw: Float = retro ? 54 : 54
                    let sh: Float = retro ? 40 : 54
                    for s: Float in [-1, 1] {
                        let sp = SIMD2(p.x + s * sep, p.y)
                        if !retro {
                            b.sprite("dot", x: sp.x, y: sp.y, w: sw * 1.45, h: sh * 1.45, color: glow(color(0.45, 0.85, 1), 0.20))
                        }
                        b.sprite(retro ? "retroLancer" : "lancer", x: sp.x, y: sp.y, w: sw, h: sh, rotation: tilt)
                    }
                } else {
                    let sw: Float = retro ? 56 : 62
                    let sh: Float = retro ? 42 : 62
                    if !retro {
                        b.sprite("dot", x: p.x, y: p.y, w: sw * 1.45, h: sh * 1.45, color: glow(color(0.45, 0.85, 1), 0.22))
                    }
                    b.sprite(retro ? "retroLancer" : "lancer", x: p.x, y: p.y, w: sw, h: sh, rotation: tilt)
                }
            }
            if g.cannon.twinTime > 0 && !g.cannon.dualShip {
                for s: Float in [-1, 1] {
                    let dx = wx(s * 11)
                    if retro {
                        b.rect(x: p.x + dx - 2.5, y: p.y + 18, w: 5, h: 5, color: color(1, 0.75, 0.2))
                    } else {
                        b.sprite("dot", x: p.x + dx, y: p.y + 22, w: 12, h: 12, color: glow(color(1, 0.7, 0.25), 1.5))
                    }
                }
            }
            if g.cannon.shieldTime > 0 {
                let blink: Float = g.cannon.shieldTime < 3 && Int(time * 8) % 2 == 0 ? 0.3 : 1
                let shieldW: Float = g.cannon.dualShip ? (retro ? 104 : 106) : (retro ? 78 : 76)
                let shieldH: Float = retro ? 60 : 68
                b.sprite(retro ? "retroShieldBubble" : "shieldBubble", x: p.x, y: p.y, w: shieldW, h: shieldH,
                         rotation: retro ? 0 : t, color: glow(color(0.35, 0.85, 1), (retro ? 1.0 : 0.9) * blink))
            }
        }
    }

    /// The title screen shows a 4:3 showcase row above the menu columns.
    private func drawTitleFormation(into b: inout SpriteBatch) {
        let t = Float(time)
        let anim = Int(t * 3.5) % 2
        let parade: [EnemyKind] = [.carrier, .raptor, .skitter, .splitter, .skitter, .raptor, .carrier]
        for (i, kind) in parade.enumerated() {
            let x = wx(120 + Float(i) * 60 + 18 * sinf(t * 1.4))
            drawEnemy(kind, damaged: false, at: SIMD2(x, 600), rotation: 0, flap: sinf(t * 4 + Float(i)), animFrame: anim, flash: 0, into: &b)
        }
    }

    // MARK: HUD

    private func drawHUD(_ g: Game, into h: inout SpriteBatch, W: Float, H: Float) {
        if isRetro {
            drawBBCHUD(g, into: &h, W: W, H: H)
            return
        }
        let a = arenaRect
        let left = Float(a.minX), bot = Float(a.minY), aw = Float(a.width)
        let s = aw / bbcArenaWidth
        let cx = Float(a.midX)
        let label = color(0.6, 0.68, 0.85)
        let bright = color(0.95, 0.97, 1)
        let hi = max(g.score, scores.entries.first?.score ?? 0)

        // Sleek 4:3 Modern HD top & bottom bars
        let right = Float(a.maxX)
        let topLabelY = bot + 802 * s
        let topValY = bot + 774 * s
        h.text("SCORE", x: left + 36 * s, y: topLabelY, size: 13 * s, style: .body, align: .left, color: label, tracking: 2.5 * s)
        h.glowText(String(format: "%07d", g.score), x: left + 36 * s, y: topValY, size: 24 * s, style: .mono, align: .left,
                   color: bright, glowStrength: 0.35)

        h.text("HIGH SCORE", x: cx, y: topLabelY, size: 13 * s, style: .body, align: .center, color: color(1, 0.45, 0.4), tracking: 2.5 * s)
        h.glowText(String(format: "%07d", hi), x: cx, y: topValY, size: 24 * s, style: .mono, align: .center,
                   color: bright * 0.9, glowStrength: 0.25)

        h.text(g.isChallenge ? "CHALLENGE" : "STAGE", x: right - 36 * s, y: topLabelY, size: 13 * s, style: .body, align: .right,
               color: label, tracking: 2.5 * s)
        h.glowText("\(g.stage)", x: right - 36 * s, y: topValY, size: 28 * s, style: .display, align: .right,
                   color: Self.frameColour, glowStrength: 0.5)

        // Bottom bar: PS5 reserve ships on left, status badges center, stage badges + hit ratio on right
        let botShipY = bot + 16 * s
        for i in 0..<min(g.lives, 6) {
            h.sprite("lancer", x: left + (56 + Float(i) * 44) * s, y: botShipY, w: 34 * s, h: 34 * s)
        }
        var badges: [(String, RGBA)] = []
        if g.cannon.dualShip { badges.append(("DUAL SHIP", color(0.35, 0.95, 1))) }
        if g.cannon.twinTime > 0 { badges.append((String(format: "TWIN %.0f", ceil(g.cannon.twinTime)), color(1, 0.7, 0.25))) }
        if g.cannon.shieldTime > 0 { badges.append((String(format: "SHIELD %.0f", ceil(g.cannon.shieldTime)), color(0.35, 0.85, 1))) }
        if !badges.isEmpty {
            let status = badges.map(\.0).joined(separator: "   ")
            h.text(status, x: cx, y: bot + 8 * s, size: 15 * s, style: .mono, align: .center, color: badges[0].1)
        }
        let ratio = g.shotsFired > 0 ? Double(g.hits) / Double(g.shotsFired) * 100 : 0
        h.text(String(format: "HIT %.0f%%", ratio), x: right - 36 * s, y: bot + 8 * s, size: 15 * s, style: .mono, align: .right,
               color: bright * 0.85)

        let fives = g.stage / 5, ones = g.stage % 5
        var bx = right - 125 * s - Float(max(0, fives + ones - 1)) * 16 * s
        for k in 0..<(fives + ones) {
            let big = k < fives
            let sz: Float = big ? 18 : 12
            h.sprite("shard", x: bx, y: bot + 15 * s, w: sz * s, h: sz * s, rotation: .pi,
                     color: big ? color(1, 0.8, 0.3) : color(1, 0.5, 0.3))
            bx += 16 * s
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: max(0.55, s)) }
        if g.phase == .gameOver {
            let al = Float(min(1, g.phaseTime))
            h.glowText("GAME OVER", x: cx, y: H / 2, size: min(64 * s, aw * 0.12), style: .display,
                       color: color(1, 0.35, 0.3) * al, glowStrength: 0.8, tracking: 8 * s)
        }
    }

    private func bbcInputCode() -> String {
        switch input.lastDevice {
        case .playstation, .xbox, .gamepad: return "J"
        case .mouse: return "M"
        case .keyboard: return "K"
        }
    }

    private func drawBBCHUD(_ g: Game, into h: inout SpriteBatch, W: Float, H: Float) {
        let a = arenaRect
        let left = Float(a.minX), right = Float(a.maxX), bot = Float(a.minY), aw = Float(a.width)
        let s = aw / bbcArenaWidth
        let hi = max(g.score, scores.entries.first?.score ?? 0)
        let scoreStr = g.score == 0 ? "00" : "\(g.score)"
        let hiStr = hi == 0 ? "00" : "\(hi)"
        let red = color(1.0, 0.18, 0.16)
        let yellow = color(1.0, 0.94, 0.18)
        let cyan = color(0.15, 0.96, 1.0)
        let magenta = color(1.0, 0.24, 0.94)

        let topY = bot + 784 * s
        h.text("1UP", x: left + 36 * s, y: topY, size: 22 * s, style: .mono, align: .left, color: red, tracking: 1.5 * s)
        h.text(scoreStr, x: left + 124 * s, y: topY, size: 22 * s, style: .mono, align: .left, color: yellow, tracking: 1.5 * s)

        h.text("HI", x: left + aw * 0.44, y: topY, size: 22 * s, style: .mono, align: .right, color: red, tracking: 1.5 * s)
        h.text(hiStr, x: left + aw * 0.46, y: topY, size: 22 * s, style: .mono, align: .left, color: cyan, tracking: 1.5 * s)

        h.text(g.isChallenge ? "CHAL" : "STAGE", x: right - 98 * s, y: topY, size: 22 * s, style: .mono, align: .right, color: red, tracking: 1.5 * s)
        h.text("\(g.stage)", x: right - 36 * s, y: topY, size: 22 * s, style: .mono, align: .right, color: yellow, tracking: 1.5 * s)

        // Bottom bar: reserve starfighters on left, controller/stage tag on right
        let botY = bot + 15 * s
        for i in 0..<min(g.lives, 6) {
            h.sprite("retroLancer", x: left + (56 + Float(i) * 44) * s, y: botY, w: 38 * s, h: 28 * s)
        }
        var rightCursor = right - 36 * s
        h.text("\(g.stage)", x: rightCursor, y: bot + 6 * s, size: 22 * s, style: .mono, align: .right, color: yellow)
        rightCursor -= h.textWidth("\(g.stage)", size: 22 * s, style: .mono) + 3 * s
        h.text(bbcInputCode(), x: rightCursor, y: bot + 6 * s, size: 22 * s, style: .mono, align: .right, color: magenta)

        var statusParts: [String] = []
        if g.cannon.dualShip { statusParts.append("DUAL") }
        if g.cannon.twinTime > 0 { statusParts.append(String(format: "TWIN %.0f", ceil(g.cannon.twinTime))) }
        if g.cannon.shieldTime > 0 { statusParts.append(String(format: "SHIELD %.0f", ceil(g.cannon.shieldTime))) }
        if !statusParts.isEmpty {
            h.text(statusParts.joined(separator: "  "), x: left + aw * 0.52, y: bot + 7 * s, size: 17 * s, style: .mono,
                   align: .center, color: cyan, tracking: 1 * s)
        }

        if let bn = banner {
            let inT = Float(min(1, bn.time * 5)), outT = Float(min(1, (bn.duration - bn.time) * 4))
            let al = min(inT, outT)
            let by = bot + 410 * s
            h.text(bn.title, x: Float(a.midX), y: by, size: 30 * s, style: .mono, align: .center, color: cyan * al, tracking: 3 * s)
            if !bn.subtitle.isEmpty {
                h.text(bn.subtitle.uppercased(), x: Float(a.midX), y: by - 36 * s, size: 17 * s, style: .mono, align: .center,
                       color: color(0.95, 0.97, 1) * al, tracking: 1.5 * s)
            }
        }
        if g.phase == .gameOver {
            let al = Float(min(1, g.phaseTime))
            h.text("GAME OVER", x: Float(a.midX), y: H / 2, size: 42 * s, style: .mono, align: .center,
                   color: red * al, tracking: 4 * s)
        }
    }

    private func drawBBCTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let a = arenaRect
        let left = Float(a.minX), right = Float(a.maxX), bot = Float(a.minY), aw = Float(a.width)
        let cx = Float(a.midX), s = aw / bbcArenaWidth
        let hi = scores.entries.first?.score ?? 0
        let red = color(1.0, 0.18, 0.16)
        let yellow = color(1.0, 0.94, 0.18)
        let cyan = color(0.15, 0.96, 1.0)
        let magenta = color(1.0, 0.24, 0.94)

        let topY = bot + 784 * s
        h.text("1UP", x: left + 36 * s, y: topY, size: 22 * s, style: .mono, align: .left, color: red, tracking: 1.5 * s)
        h.text("00", x: left + 124 * s, y: topY, size: 22 * s, style: .mono, align: .left, color: yellow, tracking: 1.5 * s)
        h.text("HI", x: left + aw * 0.44, y: topY, size: 22 * s, style: .mono, align: .right, color: red, tracking: 1.5 * s)
        h.text(hi == 0 ? "00" : "\(hi)", x: left + aw * 0.46, y: topY, size: 22 * s, style: .mono, align: .left, color: cyan, tracking: 1.5 * s)
        h.text("(C) '83", x: right - 36 * s, y: topY, size: 19 * s, style: .mono, align: .right, color: cyan, tracking: 1 * s)

        let logoW = min(aw * 0.56, 560 * s), logoH = logoW * 260 / 1200
        h.sprite("logo", x: cx, y: bot + 705 * s, w: logoW, h: logoH)

        // Two clean columns below the showcase row: Scoring left, Heroes/Controls right
        let colL = left + aw * 0.26, colR = left + aw * 0.74
        let topColY = bot + 520 * s
        h.text("SCORING", x: colL, y: topColY, size: 18 * s, style: .mono, align: .center, color: yellow, tracking: 2 * s)
        let table: [(EnemyKind, String, String)] = [
            (.skitter, "GUARD", "50 / 100"),
            (.raptor, "DRONE", "80 / 160"),
            (.splitter, "SPLITTER", "100 / 200"),
            (.carrier, "QUEEN", "150 / 400")
        ]
        for (i, row) in table.enumerated() {
            let y = topColY - 40 * s - Float(i) * 40 * s
            let (name, _, _) = spriteName(row.0, health: 2, animFrame: 0)
            h.sprite(name, x: colL - 108 * s, y: y + 6 * s, w: 34 * s, h: 26 * s)
            h.text(row.1, x: colL - 66 * s, y: y, size: 15 * s, style: .mono, align: .left, color: cyan)
            h.text(row.2, x: colL + 124 * s, y: y, size: 15 * s, style: .mono, align: .right, color: color(0.95, 0.97, 1))
        }

        if Int(time / 8) % 2 == 1 {
            h.text("ZALAGAN HEROES", x: colR, y: topColY, size: 18 * s, style: .mono, align: .center, color: yellow, tracking: 2 * s)
            for (i, e) in scores.entries.prefix(6).enumerated() {
                let y = topColY - 36 * s - Float(i) * 26 * s
                let c = (lastPlacedRank == i) ? yellow : cyan
                h.text("\(i + 1). \(e.initials)", x: colR - 105 * s, y: y, size: 15 * s, style: .mono, color: c)
                h.text("\(e.score)", x: colR + 105 * s, y: y, size: 15 * s, style: .mono, align: .right, color: yellow)
            }
        } else {
            drawControls(into: &h, x: colR, y: topColY, s: s * 0.92)
        }

        // Crisp BBC menu items cleanly below columns
        menuRects = []
        let items = titleItems()
        let menuTop = bot + 275 * s
        for (i, item) in items.enumerated() {
            let y = menuTop - Float(i) * 42 * s
            let sel = i == menuIndex
            let tw = h.textWidth(item, size: 22 * s, style: .mono, tracking: 2 * s)
            menuRects.append(CGRect(x: CGFloat(cx - tw / 2 - 30 * s), y: CGFloat(y - 10 * s),
                                    width: CGFloat(tw + 60 * s), height: CGFloat(36 * s)))
            if sel {
                let c = Int(time * 6) % 2 == 0 ? cyan : yellow
                h.text(">", x: cx - tw / 2 - 22 * s, y: y, size: 22 * s, style: .mono, align: .center, color: c)
            }
            h.text(item, x: cx, y: y, size: 22 * s, style: .mono, align: .center,
                   color: sel ? yellow : color(0.85, 0.9, 1), tracking: 2 * s)
        }

        h.text("M mute   G display   F full screen   Esc pause", x: cx, y: bot + 16 * s, size: 14 * s, style: .mono,
               align: .center, color: cyan, tracking: 1 * s)
        h.text("\(bbcInputCode())1", x: right - 36 * s, y: bot + 14 * s, size: 18 * s, style: .mono, align: .right, color: magenta)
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
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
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
        let a = arenaRect
        let left = Float(a.minX), bot = Float(a.minY), aw = Float(a.width)
        let cx = Float(a.midX), s = aw / bbcArenaWidth
        let logoW = min(aw * 0.56, 560 * s), logoH = logoW * 260 / 1200
        let ly = bot + 720 * s
        h.sprite("dot", x: cx, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.6, 0.3, 1), 0.2))
        h.sprite("logo", x: cx, y: ly, w: logoW, h: logoH)

        drawMenuItems(titleItems(), into: &h, W: W, topY: bot + 265 * s, s: s * 0.92)

        // Two balanced 4:3 columns below the showcase row: Scoring left, Top Scores / Controls right
        let colL = left + aw * 0.26, colR = left + aw * 0.74
        let topColY = bot + 520 * s
        h.text("SCORING", x: colL, y: topColY, size: 17 * s, style: .display, align: .center, color: color(1, 0.8, 0.35),
               tracking: 4 * s)
        h.text("FORMATION  /  DIVING", x: colL, y: topColY - 22 * s, size: 11 * s, style: .body, align: .center,
               color: color(0.6, 0.66, 0.8), tracking: 1.5 * s)
        let table: [(EnemyKind, String, String)] = [
            (.skitter, "GUARD", "50 / 100"),
            (.raptor, "DRONE", "80 / 160"),
            (.splitter, "SPLITTER", "100 / 200"),
            (.carrier, "QUEEN", "150 / 400")
        ]
        for (i, row) in table.enumerated() {
            let y = topColY - 62 * s - Float(i) * 44 * s
            let (name, wSize, hSize) = spriteName(row.0, health: 2)
            h.sprite("dot", x: colL - 108 * s, y: y + 6 * s, w: wSize * 0.9 * s, h: hSize * 0.9 * s, color: glow(tint(row.0), 0.16))
            h.sprite(name, x: colL - 108 * s, y: y + 6 * s, w: wSize * 0.68 * s, h: hSize * 0.68 * s)
            h.text(row.1, x: colL - 66 * s, y: y, size: 14 * s, style: .body, align: .left, color: color(0.7, 0.85, 1))
            h.text(row.2, x: colL + 126 * s, y: y, size: 15 * s, style: .mono, align: .right, color: color(0.92, 0.95, 1))
        }
        h.text("Queens drop salvage (T twin / S shield) & fire tractor beams", x: colL, y: topColY - 226 * s, size: 11 * s, style: .body,
               align: .center, color: color(0.65, 0.72, 0.86))

        if Int(time / 8) % 2 == 1 {
            h.text("TOP SCORES", x: colR, y: topColY, size: 17 * s, style: .display, align: .center, color: color(1, 0.8, 0.35),
                   tracking: 4 * s)
            for (i, e) in scores.entries.prefix(6).enumerated() {
                let y = topColY - 34 * s - Float(i) * 26 * s
                let c = (lastPlacedRank == i) ? color(1, 0.9, 0.4) : color(0.82, 0.86, 0.96)
                h.text("\(i + 1). \(e.initials)", x: colR - 100 * s, y: y, size: 16 * s, style: .mono, color: c)
                h.text("\(e.score)", x: colR + 100 * s, y: y, size: 16 * s, style: .mono, align: .right, color: c)
            }
        } else {
            drawControls(into: &h, x: colR, y: topColY, s: s * 0.94)
        }
        h.text("M mute   G display   F full screen   Esc pause", x: cx, y: bot + 16 * s, size: 13 * s, style: .body,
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
        let s = max(0.55, min(1.6, H / effectiveViewWorldHeight))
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
            if displayMode == .modern && g.cannon.alive {
                effects.exhaust(at: v2(g.cannon.position) - SIMD2(0, 18), dir: SIMD2(0, -1), shipVel: .zero, amount: 0.35, dt: Float(fixedStep))
            }
            let scrollSpd: Double = displayMode == .modern ? (40 + 900 * Double(warp)) : (40 + 100 * Double(warp))
            starScroll += fixedStep * scrollSpd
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

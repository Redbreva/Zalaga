import AppKit
import BBCController
import BBCFrame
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
    /// The title page's extra pages, on F5, F6 and F7.
    enum Page { case none, scores, controls, scoring }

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

    // The arena (Game.width stretched to 4:3, 1066.67 x 800 world units) fills the whole 4:3 picture. The score
    // line's 44-point black band lies over its top and a 24-point band for the spare ships over its bottom, where
    // the HUD has always been; the formation and the cannon sit clear of both.
    private let viewWorldHeight = Float(Game.height)
    private let bbcArenaWidth: Float = Float(Game.height * 4.0 / 3.0)
    private var viewPoints = CGSize(width: 1024, height: 768)
    private var pixelHeight: Float = 1536
    private var warp: Float = 0
    private var starScroll: Double = 0

    private var isRetro: Bool { displayMode != .modern }
    private var activeArenaWidth: Float { bbcArenaWidth }
    private var worldXScale: Float { bbcArenaWidth / Float(Game.width) }
    private var activeCam: SIMD2<Float> { SIMD2(bbcArenaWidth / 2, Float(Game.height) / 2) }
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
    private var banner: Banner?
    private var fade: Float = 0
    private var gameOverTime = 0.0
    private var initials: [Character] = ["A", "A", "A"]
    private var initialsCursor = 0
    private var lastPlacedRank: Int?
    private var muted = false
    /// F8: keyboard only (the default), or the mouse or a joystick as well; kept between runs.
    let controllerSession: BBCControllerSession
    private var controlMode: ControlMode { controllerSession.mode }
    private var musicOn = true
    private let musicVolume: Double
    private var page: Page = .none
    /// The function-key strip's place in the host view (points, y up), the view's size, and the key under the mouse.
    var stripRect: CGRect = .zero
    var hostViewSize: CGSize = .zero
    var stripHover: Int?

    static let frameColour = color(0.35, 0.55, 1.0)

    init(renderer: Renderer, audio: AudioEngine, input: InputManager) {
        self.renderer = renderer
        self.atlas = renderer.atlas
        self.audio = audio
        self.input = input
        self.controllerSession = BBCControllerSession(monitor: input.controllerMonitor, allowedModes: [.keys, .mouse, .joystick])
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        musicVolume = audio.musicVolume
        renderer.setEmptyField()
        audio.startSong(Song.title, loop: true)
    }

    private var isTitle: Bool { screen == .title }
    private var isEntry: Bool { screen == .initials }

    /// Points per world unit, and the arena's rectangle in view points.
    private var scale: Float { Float(viewPoints.height) / viewWorldHeight }
    private var arenaRect: CGRect {
        let s = CGFloat(scale)
        let left = viewPoints.width / 2 - CGFloat(activeArenaWidth) / 2 * s
        let bottom = viewPoints.height / 2 - CGFloat(activeCam.y) * s
        return CGRect(x: left, y: bottom, width: CGFloat(activeArenaWidth) * s, height: CGFloat(Game.height) * s)
    }

    // MARK: Screens

    func startGame() {
        controllerSession.clearPauseBanner()
        input.dropStartKeys()
        let g = Game(seed: UInt64(Date().timeIntervalSince1970))
        game = g
        screen = .playing
        page = .none
        effects.reset()
        fade = 0
        audio.tractorOn = false
        audio.startSong(nil, loop: false)
        handle(g.drainEvents())
    }

    private func returnToTitle() {
        controllerSession.clearPauseBanner()
        game = nil
        screen = .title
        page = .none
        effects.reset()
        audio.tractorOn = false
        audio.startSong(Song.title, loop: true)
        fade = 0
    }

    func pauseIfPlaying() {
        if screen == .playing {
            screen = .paused
            audio.tractorOn = false
            input.clearAll()
        }
    }

    func toggleMute() {
        muted.toggle()
        audio.masterMuted = muted
    }

    func toggleMusic() {
        musicOn.toggle()
        audio.musicVolume = musicOn ? musicVolume : 0
    }

    /// F12: Hi-Res or the BBC Micro picture.
    func cycleDisplayMode() {
        displayMode = displayMode == .modern ? .micro : .modern
        UserDefaults.standard.set(displayMode.rawValue, forKey: "displayMode")
    }

    /// The display to start in: Classic the first time the game is run, then the one last chosen.
    func restoreDisplayMode() {
        displayMode = (UserDefaults.standard.object(forKey: "displayMode") as? Int).flatMap(DisplayMode.init(rawValue:)) ?? .micro
    }

    /// Leaves the game for the title page, by way of the initials if the score has made the table.
    private func abandonGame() {
        if let g = game, scores.qualifies(g.score) { beginInitials() } else { returnToTitle() }
    }

    // MARK: Function keys

    /// The twelve keys on the strip, as they stand now.
    func stripKeys() -> [StripKey] {
        let paused = screen == .paused
        let playing = screen == .playing || paused
        return [
            StripKey(label: "F1", title: isTitle ? "PLAY" : (paused ? "RESUME" : "PLAYING"),
                     state: isTitle || paused ? .normal : (isEntry ? .dim : .on)),
            StripKey(label: "F2", title: "PAUSE", status: paused ? "ON" : "", state: playing ? (paused ? .on : .normal) : .dim),
            StripKey(label: "F3", title: "SOUND", status: muted ? "OFF" : "ON"),
            StripKey(label: "F4", title: "MUSIC", status: musicOn ? "ON" : "OFF"),
            StripKey(label: "F5", title: "HI-SCORES", state: isTitle ? (page == .scores ? .on : .normal) : .dim),
            StripKey(label: "F6", title: "CONTROLS", state: isTitle ? (page == .controls ? .on : .normal) : .dim),
            StripKey(label: "F7", title: "SCORING", state: isTitle ? (page == .scoring ? .on : .normal) : .dim),
            StripKey(label: "F8", title: "CONTROL", status: controllerSession.mode.title,
                     state: isTitle || paused ? (controllerSession.f8IsHighlighted ? .on : .normal) : .dim),
            .unused(9),
            StripKey(label: "F10", title: "FULLSCRN"),
            StripKey.endGame(isActiveGame: playing, state: playing ? .normal : .dim),
            StripKey(label: "F12", title: "HI-RES", status: isRetro ? "OFF" : "ON", state: isRetro ? .normal : .on),
        ]
    }

    /// A function key pressed, or its button on the strip clicked (1-12).
    func pressKey(_ f: Int) {
        let keys = stripKeys()
        guard (1 ... 12).contains(f), keys[f - 1].state != .dim else { return }
        switch f {
        case 1:
            if isTitle { page = .none; audio.menuSelect(); startGame() } else if screen == .paused { controllerSession.clearPauseBanner(); screen = .playing }
        case 2: if screen == .paused { controllerSession.clearPauseBanner(); screen = .playing } else { pauseIfPlaying() }
        case 3: toggleMute()
        case 4: toggleMusic()
        case 5: page = page == .scores ? .none : .scores; audio.menuMove()
        case 6: page = page == .controls ? .none : .controls; audio.menuMove()
        case 7: page = page == .scoring ? .none : .scoring; audio.menuMove()
        case 8:
            controllerSession.cycleMode()
            input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
            audio.menuMove()
        case 10: host?.toggleFullscreen()
        case 11: abandonGame()
        case 12: cycleDisplayMode()
        default: break
        }
    }

    // MARK: Update

    func update(dt rawDt: Double, viewPoints: CGSize, pixelHeight: CGFloat) {
        let dt = min(rawDt, 0.1)
        self.viewPoints = viewPoints
        self.pixelHeight = Float(pixelHeight)
        time += dt
        fade = min(1, fade + Float(dt) * 1.6)

        let isPausedState = (screen == .paused)
        let isActivePlaying = (screen == .playing)
        let ctrlTick = controllerSession.tick(dt: dt, isPlaying: isActivePlaying, isPaused: isPausedState, allowBatteryPopup: isActivePlaying || isTitle)
        input.setDevices(mouse: controllerSession.isMouseActive, controller: controllerSession.isJoystickActive)
        if ctrlTick.shouldAutoPause { pauseIfPlaying() }
        for (code, f) in KeyStrip.fKeyCodes where input.wasPressed(code) { pressKey(f) }
        if input.wasPressed(InputManager.K.m) && !isEntry { toggleMute() }
        if input.wasPressed(InputManager.K.g) && !isEntry { cycleDisplayMode() }
        if input.wasPressed(InputManager.K.f) && !isEntry { host?.toggleFullscreen() }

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

    private func updateTitle(_ dt: Double) {
        let m = input.menu()
        // A click counts only with MOUSE chosen on F8.
        if page != .none, m.back || input.mouseClicked { page = .none; audio.menuMove(); return }
        if m.confirm || input.mouseClicked {
            page = .none
            audio.menuSelect()
            startGame()
        }
    }

    private func updatePaused(_ dt: Double) {
        let m = input.menu()
        // The drop-out screen offers Space for the keys
        if m.pause || m.back || (controllerSession.pauseBanner == .disconnected && m.confirm) {
            controllerSession.clearPauseBanner()
            screen = .playing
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
            pauseIfPlaying()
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
        let viewH = viewWorldHeight, viewW = viewH * aspect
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
        case .title: drawTitle(into: &hud, W: W, H: H)
        case .playing: if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
        case .paused:
            if let g = game { drawHUD(g, into: &hud, W: W, H: H) }
            drawPaused(into: &hud, W: W, H: H)
        case .initials: drawInitials(into: &hud, W: W, H: H)
        }
        if controllerSession.showLowBatteryBanner {
            BBCOverlay.drawLowBatteryBanner(percent: controllerSession.lowBatteryToastPercent, time: time, viewWidth: W, viewHeight: H, into: &hud)
        }
        frame.world = world.items
        frame.hud = hud.items
        if stripRect.width > 0, hostViewSize.width > 0 {
            var strip = SpriteBatch(atlas: atlas)
            KeyStrip.draw(stripKeys(), into: &strip, strip: stripRect, hover: stripHover)
            frame.overlay = strip.items
            let vw = Float(hostViewSize.width), vh = Float(hostViewSize.height)
            frame.overlayXform = SIMD4(vw / 2, vh / 2, 2 / vw, 2 / vh)
        }
        let bloomAmt: Float = displayMode == .modern ? 0.85 : 0.0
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

    /// The title page's parade of the squadron, under the logo.
    private func drawTitleFormation(into b: inout SpriteBatch) {
        let t = Float(time)
        let anim = Int(t * 3.5) % 2
        let parade: [EnemyKind] = [.carrier, .raptor, .skitter, .splitter, .skitter, .raptor, .carrier]
        for (i, kind) in parade.enumerated() {
            let x = wx(120 + Float(i) * 60 + 18 * sinf(t * 1.4))
            drawEnemy(kind, damaged: false, at: SIMD2(x, 490), rotation: 0, flap: sinf(t * 4 + Float(i)), animFrame: anim, flash: 0, into: &b)
        }
    }

    // MARK: HUD

    private let bbcRed = color(1.0, 0.18, 0.16)
    private let bbcYellow = color(1.0, 0.94, 0.18)
    private let bbcCyan = color(0.15, 0.96, 1.0)
    private let bbcMagenta = color(1.0, 0.24, 0.94)

    /// The score line along the top of the picture, as on the BBC: SCORE, HIGH and STAGE, on its own black band
    /// so that squadrons arriving from above never cross it.
    private func drawScoreLine(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let retro = isRetro
        let style: FontStyle = retro ? .mono : .display
        let size = (retro ? 21 : 24) * s, track = (retro ? 1.5 : 3) * s
        let y = H - 32 * s
        let score = game?.score ?? 0, stage = game?.stage ?? 1
        let hi = max(score, scores.entries.first?.score ?? 0)
        h.rect(x: 0, y: H - 44 * s, w: W, h: 44 * s, color: RGBA(0, 0, 0, 1))
        func pair(_ label: String, _ v: String, _ x: Float, _ align: TextAlign, _ lc: RGBA, _ vc: RGBA) {
            let lw = h.textWidth(label + "  ", size: size, style: style, tracking: track)
            let total = lw + h.textWidth(v, size: size, style: style, tracking: track)
            let x0 = align == .left ? x : (align == .center ? x - total / 2 : x - total)
            h.text(label, x: x0, y: y, size: size, style: style, color: lc, tracking: track)
            h.text(v, x: x0 + lw, y: y, size: size, style: style, color: vc, tracking: track)
        }
        let stageLabel = game?.isChallenge == true ? "CHALLENGE" : "STAGE"
        if retro {
            pair("SCORE", score == 0 ? "00" : "\(score)", 32 * s, .left, bbcRed, bbcYellow)
            pair("HIGH", hi == 0 ? "00" : "\(hi)", W / 2, .center, bbcRed, bbcCyan)
            pair(stageLabel, "\(stage)", W - 32 * s, .right, bbcRed, bbcYellow)
        } else {
            let value = color(0.97, 0.98, 1.0), blue = color(0.37, 0.82, 1.0)
            pair("SCORE", String(format: "%07d", score), 32 * s, .left, blue, value)
            pair("HIGH", String(format: "%07d", hi), W / 2, .center, color(1.0, 0.85, 0.43), value)
            pair(stageLabel, "\(stage)", W - 32 * s, .right, blue, value)
        }
    }

    private func drawHUD(_ g: Game, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let retro = isRetro
        drawScoreLine(into: &h, W: W, H: H)
        // Spare ships along the bottom left, power-ups in the middle and the hit rate on the right, on their own black band.
        h.rect(x: 0, y: 0, w: W, h: 24 * s, color: RGBA(0, 0, 0, 1))
        for i in 0..<min(g.lives, 8) {
            h.sprite(retro ? "retroLancer" : "lancer", x: (45 + Float(i) * 32) * s, y: 12 * s, w: (retro ? 26 : 22) * s, h: (retro ? 20 : 22) * s)
        }
        var badges: [(String, RGBA)] = []
        if g.cannon.dualShip { badges.append(("DUAL SHIP", color(0.35, 0.95, 1))) }
        if g.cannon.twinTime > 0 { badges.append((String(format: "TWIN %.0f", ceil(g.cannon.twinTime)), color(1, 0.7, 0.25))) }
        if g.cannon.shieldTime > 0 { badges.append((String(format: "SHIELD %.0f", ceil(g.cannon.shieldTime)), color(0.35, 0.85, 1))) }
        if !badges.isEmpty {
            h.text(badges.map(\.0).joined(separator: "   "), x: W / 2, y: 6 * s, size: 15 * s, style: .mono, align: .center,
                   color: retro ? bbcCyan : badges[0].1)
        }
        if retro {
            let code = bbcInputCode(), stage = "\(g.stage)"
            h.text(stage, x: W - 32 * s, y: 5 * s, size: 17 * s, style: .mono, align: .right, color: bbcYellow)
            h.text(code, x: W - 32 * s - h.textWidth(stage, size: 17 * s, style: .mono) - 3 * s, y: 5 * s, size: 17 * s, style: .mono,
                   align: .right, color: bbcMagenta)
        } else {
            let ratio = g.shotsFired > 0 ? Double(g.hits) / Double(g.shotsFired) * 100 : 0
            h.text(String(format: "HIT %.0f%%", ratio), x: W - 32 * s, y: 6 * s, size: 14 * s, style: .mono, align: .right,
                   color: color(0.56, 0.64, 0.75))
        }

        if let bn = banner { drawBanner(bn, into: &h, W: W, H: H, s: s) }
        if g.phase == .gameOver {
            let al = Float(min(1, g.phaseTime))
            if retro {
                h.text("GAME OVER", x: W / 2, y: H / 2, size: 42 * s, style: .mono, align: .center, color: bbcRed * al, tracking: 4 * s)
            } else {
                h.glowText("GAME OVER", x: W / 2, y: H / 2, size: 64 * s, style: .display, color: color(1, 0.35, 0.3) * al,
                           glowStrength: 0.8, tracking: 8 * s)
            }
        }
    }

    private func bbcInputCode() -> String {
        switch input.lastDevice {
        case .playstation, .xbox, .gamepad: return "J"
        case .mouse: return "M"
        case .keyboard: return "K"
        }
    }

    private func drawBanner(_ bn: Banner, into h: inout SpriteBatch, W: Float, H: Float, s: Float) {
        let inT = Float(min(1, bn.time * 4)), outT = Float(min(1, (bn.duration - bn.time) * 3))
        let a = min(inT, outT)
        let y = H * 0.42
        if isRetro {
            h.text(bn.title, x: W / 2, y: y, size: 30 * s, style: .mono, align: .center, color: bbcCyan * a, tracking: 3 * s)
            if !bn.subtitle.isEmpty {
                h.text(bn.subtitle.uppercased(), x: W / 2, y: y - 36 * s, size: 17 * s, style: .mono, align: .center,
                       color: color(0.95, 0.97, 1) * a, tracking: 1.5 * s)
            }
            return
        }
        h.glowText(bn.title, x: W / 2, y: y, size: 36 * s, style: .display, color: bn.tint * a, glowStrength: 0.5, tracking: 5 * s)
        if !bn.subtitle.isEmpty {
            h.text(bn.subtitle, x: W / 2, y: y - 40 * s, size: 18 * s, style: .body, align: .center, color: color(0.85, 0.9, 1) * a,
                   tracking: 1 * s)
        }
    }

    /// The pause screen: no menu, the keys are on the strip.
    private func drawPaused(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let retro = isRetro
        h.rect(x: 0, y: 24 * s, w: W, h: H - 68 * s, color: RGBA(0, 0, 0, 0.6))
        if retro {
            h.text("PAUSED", x: W / 2, y: H * 0.56, size: 48 * s, style: .mono, align: .center, color: bbcYellow, tracking: 6 * s)
        } else {
            h.glowText("PAUSED", x: W / 2, y: H * 0.56, size: 56 * s, style: .display, color: color(0.85, 0.95, 1), glowStrength: 0.5,
                       tracking: 10 * s)
        }
        switch controllerSession.pauseBanner {
        case .disconnected:
            h.text("CONTROLLER DISCONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(1.0, 0.38, 0.24))
            h.text("RECONNECT OR PRESS SPACE / F1 FOR KEYS", x: W / 2, y: H * 0.44, size: 14 * s, style: retro ? .mono : .body, align: .center, color: color(0.92, 0.96, 1))
        case .reconnected:
            h.text("CONTROLLER RECONNECTED", x: W / 2, y: H * 0.49, size: 18 * s, style: .mono, align: .center, color: color(0.45, 0.96, 0.44))
            h.text("F1, F2, ESC OR OPTIONS TO RESUME", x: W / 2, y: H * 0.44, size: 14 * s, style: retro ? .mono : .body, align: .center, color: color(0.92, 0.96, 1))
        case .none:
            h.text("F2 OR ESC TO CARRY ON", x: W / 2, y: H * 0.46, size: 15 * s, style: retro ? .mono : .body,
                   align: .center, color: retro ? bbcCyan : color(0.75, 0.84, 0.95), tracking: 1.5 * s)
        }
        h.text("F11 TO END GAME (RETURN TO TITLE)", x: W / 2, y: H * 0.39, size: 14 * s, style: .mono, align: .center, color: retro ? bbcYellow : color(1, 0.85, 0.45))
        h.text("F8: \(controllerSession.statusText(showNoController: false))", x: W / 2, y: H * 0.34, size: 14 * s, style: .mono, align: .center, color: retro ? bbcCyan : color(0.37, 0.82, 1.0))
    }

    // MARK: Title page

    private struct PageStyle {
        let head: FontStyle, body: FontStyle
        let gold: RGBA, accent: RGBA, ink: RGBA, grey: RGBA
    }

    private var pageStyle: PageStyle {
        isRetro
            ? PageStyle(head: .mono, body: .mono, gold: bbcYellow, accent: bbcCyan, ink: color(0.95, 0.97, 1), grey: bbcCyan * 0.8)
            : PageStyle(head: .display, body: .body, gold: color(1, 0.85, 0.45), accent: color(0.37, 0.82, 1.0), ink: color(0.88, 0.94, 1),
                        grey: color(0.56, 0.64, 0.75))
    }

    private func drawTitle(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let st = pageStyle
        if page != .none {
            // The F5-F7 pages have a solid background of their own, so the parade doesn't show through.
            h.rect(x: 0, y: 0, w: W, h: H, color: isRetro ? RGBA(0, 0, 0, 1) : color(0.012, 0.02, 0.045))
        }
        drawScoreLine(into: &h, W: W, H: H)
        switch page {
        case .scores: drawScoresPage(into: &h, W: W, H: H); return
        case .controls: drawControlsPage(into: &h, W: W, H: H); return
        case .scoring: drawScoringPage(into: &h, W: W, H: H); return
        case .none: break
        }
        let logoW = 560 * s, logoH = logoW * 260 / 1200
        let ly = H * 0.80
        if !isRetro { h.sprite("dot", x: W / 2, y: ly, w: logoW * 1.4, h: logoH * 1.6, color: glow(color(0.6, 0.3, 1), 0.2)) }
        if isRetro {
            let w = BBCTitle.white, c = BBCTitle.cyan, m = BBCTitle.magenta
            BBCTitle.draw("ZALAGA", into: &h, cx: W / 2, cy: ly, width: logoW, maxPixel: 13 * s, rows: [w, w, c, c, c, m, m, m])
        } else {
            h.sprite("logo", x: W / 2, y: ly, w: logoW, h: logoH)
        }
        let blink: Float = Int(time * 2) % 2 == 0 ? 1 : 0.55
        // Each line of text on its own translucent black, so the stars and planet don't run through it.
        let press = controllerSession.isMouseActive ? "PRESS SPACE, F1 OR CLICK TO PLAY" : "PRESS SPACE OR F1 TO PLAY"
        let pressStyle: FontStyle = isRetro ? .mono : .display
        let pressSize = (isRetro ? 24 : 25) * s, pressTracking = (isRetro ? 2 : 3) * s
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.38, width: h.textWidth(press, size: pressSize, style: pressStyle, tracking: pressTracking), size: pressSize, scale: s, style: panel)
        h.glowText(press, x: W / 2, y: H * 0.38, size: pressSize, style: pressStyle, color: st.gold * blink,
                   glowStrength: isRetro ? 0 : 0.3, tracking: pressTracking)
        let shown = min(scores.entries.count, 3)
        if shown > 0 { TitlePanel.rows(into: &h, cx: W / 2, first: H * 0.29, last: H * 0.29 - Float(shown - 1) * 26 * s, width: 268 * s, scale: s, style: panel) }
        for (i, e) in scores.entries.prefix(3).enumerated() {
            let y = H * 0.29 - Float(i) * 26 * s
            let c = lastPlacedRank == i ? st.gold : st.ink
            h.text("\(i + 1).", x: W / 2 - 110 * s, y: y, size: 18 * s, style: .mono, color: st.accent)
            h.text(e.initials, x: W / 2 - 70 * s, y: y, size: 18 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 110 * s, y: y, size: 18 * s, style: .mono, align: .right, color: c)
        }
        let hint = "F5 HIGH SCORES   ·   F6 CONTROLS   ·   F7 SCORING"
        TitlePanel.line(into: &h, cx: W / 2, y: H * 0.07, width: h.textWidth(hint, size: 14 * s, style: st.body, tracking: 1 * s), size: 14 * s, scale: s, style: panel)
        h.text(hint, x: W / 2, y: H * 0.07, size: 14 * s, style: st.body, align: .center,
               color: st.grey, tracking: 1 * s)
    }

    /// Behind title text: 70% black in Hi-Res; solid black in the BBC Micro picture, whose field is already
    /// black, so the stars stop cleanly at the panel's edge.
    private var panel: TitlePanel.Style { .standard(bbc: isRetro) }

    private func pageHeading(_ title: String, into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let st = pageStyle
        if isRetro {
            h.text(title, x: W / 2, y: H * 0.80, size: 36 * s, style: .mono, align: .center, color: st.gold, tracking: 4 * s)
        } else {
            h.glowText(title, x: W / 2, y: H * 0.80, size: 40 * s, style: .display, color: st.gold, glowStrength: 0.4, tracking: 6 * s)
        }
    }

    private func pageFooter(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        h.text("ESC TO CLOSE   ·   SPACE TO PLAY", x: W / 2, y: H * 0.07, size: 14 * s, style: pageStyle.body, align: .center,
               color: pageStyle.grey, tracking: 1 * s)
    }

    /// F5: the whole high-score table.
    private func drawScoresPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let st = pageStyle
        pageHeading("HIGH SCORES", into: &h, W: W, H: H)
        let top = H * 0.70
        h.text("NAME", x: W / 2 - 150 * s, y: top, size: 14 * s, style: st.body, color: st.grey, tracking: 2 * s)
        h.text("SCORE", x: W / 2 + 70 * s, y: top, size: 14 * s, style: st.body, align: .right, color: st.grey, tracking: 2 * s)
        h.text("STAGE", x: W / 2 + 180 * s, y: top, size: 14 * s, style: st.body, align: .right, color: st.grey, tracking: 2 * s)
        for (i, e) in scores.entries.prefix(8).enumerated() {
            let y = top - 44 * s - Float(i) * 40 * s
            let c = lastPlacedRank == i ? st.gold : st.ink
            h.text("\(i + 1).", x: W / 2 - 200 * s, y: y, size: 22 * s, style: .mono, color: st.accent)
            h.text(e.initials, x: W / 2 - 150 * s, y: y, size: 22 * s, style: .mono, color: c)
            h.text("\(e.score)", x: W / 2 + 70 * s, y: y, size: 22 * s, style: .mono, align: .right, color: c)
            h.text("\(e.planet)", x: W / 2 + 180 * s, y: y, size: 22 * s, style: .mono, align: .right, color: st.grey)
        }
        pageFooter(into: &h, W: W, H: H)
    }

    /// F6: the keyboard, mouse and controller.
    private func drawControlsPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let st = pageStyle
        pageHeading("CONTROLS", into: &h, W: W, H: H)
        let groups: [(String, [(String, String)])] = [
            ("KEYBOARD", [("Move", "← →  or  A D"), ("Fire", "Space  Z  Return"), ("Pause", "F2  Esc  P")]),
            ("MOUSE", [("Move", "The cannon follows the pointer"), ("Fire", "Click")]),
            ("CONTROLLER", [("Move", "Left stick or D-pad"), ("Fire", "A / ✕, X / □, or a trigger"), ("Pause", "Menu / Options")]),
        ]
        var y = H * 0.70
        for (heading, rows) in groups {
            h.text(heading, x: W / 2, y: y, size: 16 * s, style: st.head, align: .center, color: st.accent, tracking: 3 * s)
            y -= 28 * s
            for r in rows {
                h.text(r.0.uppercased(), x: W / 2 - 20 * s, y: y, size: 14 * s, style: st.body, align: .right, color: st.grey, tracking: 2 * s)
                h.text(r.1, x: W / 2, y: y, size: 16 * s, style: .body, color: st.ink)
                y -= 24 * s
            }
            y -= 18 * s
        }
        h.text("F8 CHOOSES KEYS, MOUSE OR JOYSTICK   ·   NOW: \(controllerSession.statusText(showNoController: true))", x: W / 2, y: H * 0.105, size: 15 * s, style: .body,
               align: .center, color: color(1, 0.85, 0.45), tracking: 1.5 * s)
        pageFooter(into: &h, W: W, H: H)
    }

    /// F7: what each alien is worth.
    private func drawScoringPage(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
        let st = pageStyle
        pageHeading("SCORING", into: &h, W: W, H: H)
        h.text("IN FORMATION  /  DIVING", x: W / 2, y: H * 0.72, size: 14 * s, style: st.body, align: .center, color: st.grey, tracking: 2 * s)
        let rows: [(EnemyKind, String)] = [(.skitter, "GUARD"), (.raptor, "DRONE"), (.splitter, "SPLITTER"), (.carrier, "QUEEN")]
        for (i, r) in rows.enumerated() {
            let y = H * 0.62 - Float(i) * 64 * s
            let (name, wSize, hSize) = spriteName(r.0, health: 2)
            if !isRetro {
                h.sprite("dot", x: W / 2 - 150 * s, y: y + 8 * s, w: wSize * 1.1 * s, h: hSize * 1.1 * s, color: glow(tint(r.0), 0.16))
            }
            h.sprite(name, x: W / 2 - 150 * s, y: y + 8 * s, w: wSize * 0.9 * s, h: hSize * 0.9 * s)
            h.text(r.1, x: W / 2 - 100 * s, y: y, size: 20 * s, style: st.body, color: st.accent)
            h.text("\(r.0.formationPoints) / \(r.0.divePoints)", x: W / 2 + 170 * s, y: y, size: 20 * s, style: .mono, align: .right,
                   color: st.gold)
        }
        h.text("Queens drop salvage (T twin cannons / S shield) and fire tractor beams.", x: W / 2, y: H * 0.30, size: 16 * s,
               style: .body, align: .center, color: color(0.72, 0.82, 0.90))
        pageFooter(into: &h, W: W, H: H)
    }

    private func drawInitials(into h: inout SpriteBatch, W: Float, H: Float) {
        let s = H / 768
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

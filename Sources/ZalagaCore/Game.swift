import Foundation

// MARK: - Input

public struct InputState: Sendable {
    /// -1...1 (keys, stick).
    public var moveX: Double = 0
    /// When set (mouse / trackpad), the cannon slides towards this arena x.
    public var targetX: Double?
    public var fire = false

    public init(moveX: Double = 0, targetX: Double? = nil, fire: Bool = false) {
        self.moveX = moveX
        self.targetX = targetX
        self.fire = fire
    }
}

// MARK: - Flight paths

public struct Bezier: Sendable {
    public var p0, p1, p2, p3: Vec2

    public func point(_ t: Double) -> Vec2 {
        let u = 1 - t
        return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
    }

    var length: Double {
        var l = 0.0
        var prev = p0
        for i in 1...24 {
            let q = point(Double(i) / 24)
            l += q.distance(to: prev)
            prev = q
        }
        return l
    }
}

public struct FlightPath: Sendable {
    public var segments: [Bezier]
    let lengths: [Double]
    public let total: Double

    public init(_ segments: [Bezier]) {
        self.segments = segments
        lengths = segments.map(\.length)
        total = lengths.reduce(0, +)
    }

    /// Position at arc distance s (approximately constant speed).
    public func point(at s: Double) -> Vec2 {
        var rem = max(0, s)
        for (i, seg) in segments.enumerated() {
            if rem <= lengths[i] || i == segments.count - 1 {
                return seg.point(min(1, rem / max(lengths[i], 1e-6)))
            }
            rem -= lengths[i]
        }
        return segments.last?.p3 ?? .zero
    }

    public func mirrored(width: Double) -> FlightPath {
        FlightPath(segments.map { b in
            Bezier(p0: Vec2(width - b.p0.x, b.p0.y), p1: Vec2(width - b.p1.x, b.p1.y),
                   p2: Vec2(width - b.p2.x, b.p2.y), p3: Vec2(width - b.p3.x, b.p3.y))
        })
    }

    static func make(_ pts: [(Double, Double)]) -> FlightPath {
        var segs: [Bezier] = []
        var i = 0
        while i + 3 < pts.count {
            segs.append(Bezier(p0: Vec2(pts[i].0, pts[i].1), p1: Vec2(pts[i + 1].0, pts[i + 1].1),
                               p2: Vec2(pts[i + 2].0, pts[i + 2].1), p3: Vec2(pts[i + 3].0, pts[i + 3].1)))
            i += 3
        }
        return FlightPath(segs)
    }
}

// MARK: - Entities

public enum EnemyKind: Sendable, Equatable {
    case skitter, raptor, carrier, splitter, shard

    public var formationPoints: Int {
        switch self {
        case .skitter: return 50
        case .raptor: return 80
        case .carrier: return 150
        case .splitter: return 100
        case .shard: return 100
        }
    }

    public var divePoints: Int {
        switch self {
        case .skitter: return 100
        case .raptor: return 160
        case .carrier: return 400
        case .splitter: return 200
        case .shard: return 100
        }
    }
}

public enum EnemyMode: Sendable {
    case waiting(Double)
    case entering
    case toSlot
    case formation
    case diving
    case beaming(Double)
    case passing
    case free
}

public struct Enemy: Sendable {
    public var kind: EnemyKind
    public var row: Int
    public var col: Int
    public var position: Vec2
    public var heading: Double = -.pi / 2
    public var mode: EnemyMode
    public var path: FlightPath?
    public var s: Double = 0
    public var speed: Double
    public var health: Int
    public var alive = true
    public var beamHover = false
    public var shotsLeft = 0
    public var fireClock: Double = 0
    public var velocity: Vec2 = .zero
    public var flash: Double = 0

    public var inFormation: Bool { if case .formation = mode { return true }; return false }
    public var isBeaming: Bool { if case .beaming = mode { return true }; return false }
    public var isDiving: Bool {
        switch mode {
        case .diving, .free, .beaming: return true
        default: return false
        }
    }
    public var radius: Double { kind == .carrier ? 17 : (kind == .shard ? 8 : 14) }
}

public enum CapsuleKind: Sendable, Equatable { case twin, shield }

public struct Capsule: Sendable {
    public var position: Vec2
    public var kind: CapsuleKind
}

public struct Bolt: Sendable {
    public var position: Vec2
    public var velocity: Vec2
}

public struct Cannon: Sendable {
    public var x: Double = Game.width / 2
    public var vx: Double = 0
    public var alive = true
    public var twinTime: Double = 0
    public var shieldTime: Double = 0
    public var dualShip = false
    public var invulnTime: Double = 0
    public var fireLatch = false
    public var cooldown: Double = 0
    public var position: Vec2 { Vec2(x, Game.cannonY) }
}

public enum Phase: Sendable, Equatable {
    case stageIntro, playing, dying, stageClear, gameOver
}

public enum GameEvent: Sendable {
    case fired(Vec2)
    case enemyFired(Vec2)
    case enemyHit(Vec2, EnemyKind)
    case enemyDestroyed(Vec2, EnemyKind, diving: Bool)
    case split(Vec2)
    case dive(Vec2)
    case tractorBeam(Vec2)
    case buddyBoxed(Vec2)
    case dualShipHit(Vec2)
    case capsuleDropped(Vec2)
    case capsuleCollected(CapsuleKind)
    case shieldHit(Vec2)
    case cannonDestroyed(Vec2)
    case stageStarted(Int, challenge: Bool)
    case stageCleared(Int, hits: Int, bonus: Int)
    case extraLife
    case gameOver
    case scored(Vec2, Int)
}

// MARK: - Game

public final class Game {
    public static let width: Double = 600
    public static let height: Double = 800
    public static let cannonY: Double = 56

    public private(set) var phase: Phase = .stageIntro
    public private(set) var phaseTime: Double = 0
    public private(set) var time: Double = 0
    public private(set) var stage = 1
    public private(set) var score = 0
    public private(set) var lives = 3
    public private(set) var cannon = Cannon()
    public private(set) var enemies: [Enemy] = []
    public private(set) var bolts: [Bolt] = []
    public private(set) var enemyBolts: [Bolt] = []
    public private(set) var capsules: [Capsule] = []
    public private(set) var events: [GameEvent] = []
    public private(set) var shotsFired = 0
    public private(set) var hits = 0
    public private(set) var challengeHits = 0
    public private(set) var formationTime: Double = 0
    private var diveClock: Double = 3
    private var nextExtra = 20_000
    private var rng: GameRNG

    public var isChallenge: Bool { stage % 4 == 3 }

    public init(seed: UInt64 = 1983, startStage: Int = 1) {
        rng = GameRNG(seed: seed)
        stage = startStage
        beginStage()
    }

    public func drainEvents() -> [GameEvent] {
        let e = events
        events.removeAll(keepingCapacity: true)
        return e
    }

    // MARK: Formation geometry

    /// Breathing formation: it sways while squadrons arrive, then pulses in and out.
    public func slotPosition(row: Int, col: Int) -> Vec2 {
        let settled = formationTime > 0
        let spread = settled ? 1 + 0.09 * sin(formationTime * 1.7) : 1
        let sway = settled ? 0 : 28 * sin(time * 0.9)
        let x = Game.width / 2 + (Double(col) - 4.5) * 50 * spread + sway
        let y = 700 - Double(row) * 46 - (settled ? 6 * sin(formationTime * 1.7) * Double(row) / 4 : 0)
        return Vec2(x, y)
    }

    // Entry routes (left-hand versions; mirrored for the right).
    static let routeTopSwoop = FlightPath.make([(250, 860), (250, 640), (60, 540), (130, 400),
                                               (200, 260), (400, 300), (300, 470)])
    static let routeLowSweep = FlightPath.make([(-40, 160), (170, 160), (330, 300), (300, 420),
                                               (270, 560), (90, 560), (140, 440)])
    static let routeHighArc = FlightPath.make([(-40, 760), (180, 720), (260, 520), (190, 420),
                                              (130, 330), (20, 380), (110, 500)])
    // Challenge-stage routes fly right through.
    static let routeFigureEight = FlightPath.make([(-40, 620), (200, 760), (420, 300), (300, 260),
                                                  (180, 220), (160, 520), (300, 560),
                                                  (440, 600), (520, 400), (640, 300)])
    static let routeCorkscrew = FlightPath.make([(300, 860), (300, 600), (80, 620), (120, 420),
                                                (160, 220), (480, 240), (460, 420),
                                                (440, 600), (180, 520), (-60, 120)])

    // MARK: Stage setup

    private func beginStage() {
        enemies.removeAll()
        bolts.removeAll()
        enemyBolts.removeAll()
        capsules.removeAll()
        formationTime = 0
        diveClock = 4
        challengeHits = 0
        phase = .stageIntro
        phaseTime = 0
        events.append(.stageStarted(stage, challenge: isChallenge))
        if isChallenge { buildChallenge() } else { buildFormationStage() }
    }

    private func entrySpeed() -> Double { 290 + 12 * Double(min(stage, 10)) }

    private func buildFormationStage() {
        // Slots: row 0 carriers, rows 1-2 raptors (splitters later), rows 3-4 skitters.
        func kindFor(row: Int, col: Int) -> EnemyKind {
            switch row {
            case 0: return .carrier
            case 1, 2: return (stage >= 3 && (col == 1 || col == 8)) ? .splitter : .raptor
            default: return .skitter
            }
        }
        let groups: [([(Int, Int)], FlightPath, Bool)] = [
            ([(1, 3), (1, 4), (1, 5), (1, 6), (3, 3), (3, 4), (3, 5), (3, 6)], Game.routeTopSwoop, true),
            ([(0, 3), (0, 4), (0, 5), (0, 6), (1, 1), (1, 2), (1, 7), (1, 8)], Game.routeLowSweep, false),
            ([(2, 1), (2, 2), (2, 3), (2, 4), (2, 5), (2, 6), (2, 7), (2, 8)], Game.routeLowSweep.mirrored(width: Game.width), false),
            ([(3, 0), (3, 1), (3, 2), (3, 7), (3, 8), (3, 9), (4, 0), (4, 9)], Game.routeHighArc, false),
            ([(4, 1), (4, 2), (4, 3), (4, 4), (4, 5), (4, 6), (4, 7), (4, 8)], Game.routeHighArc.mirrored(width: Game.width), false)
        ]
        for (gi, g) in groups.enumerated() {
            for (k, slot) in g.0.enumerated() {
                // Pairs alternate sides on the twin route.
                var path = g.1
                if g.2 && k % 2 == 1 { path = path.mirrored(width: Game.width) }
                let delay = 1.6 + Double(gi) * 3.4 + Double(g.2 ? k / 2 : k) * 0.16
                let kind = kindFor(row: slot.0, col: slot.1)
                enemies.append(Enemy(kind: kind, row: slot.0, col: slot.1, position: path.point(at: 0), mode: .waiting(delay),
                                     path: path, speed: entrySpeed(), health: kind == .carrier ? 2 : 1,
                                     shotsLeft: stage >= 2 ? 1 : 0, fireClock: rng.range(0.4, 1.2)))
            }
        }
    }

    private func buildChallenge() {
        let routes = [Game.routeFigureEight, Game.routeFigureEight.mirrored(width: Game.width), Game.routeCorkscrew,
                      Game.routeCorkscrew.mirrored(width: Game.width), Game.routeFigureEight]
        let kinds: [EnemyKind] = [.raptor, .skitter, .carrier, .raptor, .skitter]
        for (gi, route) in routes.enumerated() {
            for k in 0..<8 {
                let delay = 1.6 + Double(gi) * 3.0 + Double(k) * 0.14
                enemies.append(Enemy(kind: kinds[gi], row: -1, col: -1, position: route.point(at: 0), mode: .waiting(delay),
                                     path: route, speed: 340, health: 1))
            }
        }
    }

    // MARK: Step

    public func step(_ input: InputState, dt: Double) {
        time += dt
        phaseTime += dt
        switch phase {
        case .stageIntro:
            updateCannon(input, dt: dt, canFire: false)
            if phaseTime > 1.5 { phase = .playing; phaseTime = 0 }
            updateEnemies(dt: dt)
        case .playing:
            updateCannon(input, dt: dt, canFire: true)
            updateEnemies(dt: dt)
            updateBolts(dt: dt)
            if !isChallenge { scheduleDives(dt: dt) }
            checkHits()
            if phase == .playing && enemies.allSatisfy({ !$0.alive }) { clearStage() }
        case .dying:
            updateEnemies(dt: dt)
            updateBolts(dt: dt)
            let divers = enemies.contains { $0.alive && $0.isDiving }
            if phaseTime > 2.5 && !divers { afterDeath() }
        case .stageClear:
            updateCannon(input, dt: dt, canFire: false)
            updateBolts(dt: dt)
            if phaseTime > 2.6 {
                stage += 1
                beginStage()
            }
        case .gameOver:
            updateEnemies(dt: dt)
            updateBolts(dt: dt)
        }
    }

    private func updateCannon(_ input: InputState, dt: Double, canFire: Bool) {
        guard cannon.alive else { return }
        var want = clamp(input.moveX, -1, 1) * 430
        if let tx = input.targetX, abs(input.moveX) < 0.1 { want = clamp((tx - cannon.x) * 8, -460, 460) }
        cannon.vx += (want - cannon.vx) * min(1, dt * 18)
        let margin = cannon.dualShip ? 44.0 : 26.0
        cannon.x = clamp(cannon.x + cannon.vx * dt, margin, Game.width - margin)
        cannon.twinTime = max(0, cannon.twinTime - dt)
        cannon.shieldTime = max(0, cannon.shieldTime - dt)
        cannon.invulnTime = max(0, cannon.invulnTime - dt)
        cannon.cooldown -= dt
        // Holding fire auto-repeats at a measured rate; tapping fires instantly.
        let twin = cannon.dualShip || cannon.twinTime > 0
        let maxBolts = twin ? 4 : 2
        if canFire && input.fire && (!cannon.fireLatch || cannon.cooldown <= 0) && bolts.count < maxBolts {
            let p = cannon.position + Vec2(0, 22)
            if twin {
                let off = cannon.dualShip ? 14.0 : 11.0
                bolts.append(Bolt(position: p + Vec2(-off, 0), velocity: Vec2(0, 960)))
                bolts.append(Bolt(position: p + Vec2(off, 0), velocity: Vec2(0, 960)))
            } else {
                bolts.append(Bolt(position: p, velocity: Vec2(0, 960)))
            }
            shotsFired += twin ? 2 : 1
            cannon.cooldown = 0.22
            events.append(.fired(p))
        }
        cannon.fireLatch = input.fire
    }

    private func updateEnemies(dt: Double) {
        if !isChallenge && formationTime == 0 && enemies.allSatisfy({ e in
            if !e.alive { return true }
            switch e.mode { case .formation, .diving, .free, .beaming: return true; default: return false }
        }) && !enemies.isEmpty {
            formationTime = 0.001
        }
        if formationTime > 0 { formationTime += dt }

        var spawned: [Enemy] = []
        for i in enemies.indices where enemies[i].alive {
            var e = enemies[i]
            e.flash = max(0, e.flash - dt)
            let prev = e.position
            switch e.mode {
            case .waiting(let d):
                if d - dt <= 0 {
                    e.mode = isChallenge ? .passing : .entering
                    e.s = 0
                } else {
                    e.mode = .waiting(d - dt)
                }
            case .entering, .passing, .diving:
                guard let path = e.path else { break }
                e.s += e.speed * dt
                e.position = path.point(at: e.s)
                if e.s >= path.total {
                    switch e.mode {
                    case .passing:
                        e.alive = false
                    case .diving where e.beamHover:
                        e.beamHover = false
                        e.mode = .beaming(0)
                        e.heading = Double.pi / 2
                        events.append(.tractorBeam(e.position))
                    case .diving:
                        // Out of the bottom: come back in from the top to the slot.
                        let slot = slotPosition(row: e.row, col: e.col)
                        e.position = Vec2(slot.x, Game.height + 40)
                        e.mode = .toSlot
                    default:
                        e.mode = .toSlot
                    }
                }
                // Shooting during dives (and the later entries)
                if case .diving = e.mode, phase == .playing, e.shotsLeft > 0, e.position.y < 620, e.position.y > 260 {
                    e.fireClock -= dt
                    if e.fireClock <= 0 {
                        e.shotsLeft -= 1
                        e.fireClock = rng.range(0.35, 0.8)
                        fireAt(from: e.position)
                    }
                }
            case .beaming(let t):
                e.heading = Double.pi / 2
                let nt = t + dt
                if nt >= 0.35 && nt < 2.85 && phase == .playing && cannon.alive && !cannon.dualShip && cannon.invulnTime <= 0
                    && abs(cannon.x - e.position.x) < 34 {
                    if lives > 0 {
                        lives -= 1
                        cannon.dualShip = true
                        cannon.invulnTime = 1.2
                        events.append(.buddyBoxed(cannon.position))
                    } else {
                        killCannon()
                    }
                    e.mode = .toSlot
                } else if nt >= 3.0 {
                    e.mode = .toSlot
                } else {
                    e.mode = .beaming(nt)
                }
            case .toSlot:
                let slot = slotPosition(row: e.row, col: e.col)
                let d = slot - e.position
                let step = 280 * dt
                if d.length <= step {
                    e.position = slot
                    e.mode = .formation
                } else {
                    e.position += d.normalized * step
                }
            case .formation:
                e.position = slotPosition(row: e.row, col: e.col)
            case .free:
                e.position += e.velocity * dt
                e.velocity.y -= 60 * dt
                if e.position.y < -40 || e.position.x < -40 || e.position.x > Game.width + 40 { e.alive = false }
            }
            // Face the direction of travel; settle nose-up in formation or while firing a tractor beam.
            let mv = e.position - prev
            if case .formation = e.mode {
                e.heading += wrapAngle(Double.pi / 2 - e.heading) * min(1, dt * 6)
            } else if case .beaming = e.mode {
                e.heading = Double.pi / 2
            } else if mv.length > 0.01 {
                let target = mv.angle
                e.heading += wrapAngle(target - e.heading) * min(1, dt * 12)
            }
            enemies[i] = e
        }
        enemies.append(contentsOf: spawned)
        spawned.removeAll()
        if isChallenge { enemies.removeAll { !$0.alive } }
    }

    private func fireAt(from p: Vec2) {
        let target = cannon.position + Vec2(cannon.vx * 0.3, 0)
        let dir = (target - p).normalized.rotated(rng.range(-0.08, 0.08))
        let speed = 300 + 12 * Double(min(stage, 12))
        enemyBolts.append(Bolt(position: p - Vec2(0, 12), velocity: dir * speed))
        events.append(.enemyFired(p))
    }

    private func scheduleDives(dt: Double) {
        guard formationTime > 1.5 || stage > 1, cannon.alive else { return }
        diveClock -= dt
        guard diveClock <= 0 else { return }
        let remaining = enemies.filter { $0.alive }.count
        diveClock = max(0.7, (2.8 - 0.15 * Double(stage)) * (remaining < 8 ? 0.55 : 1)) * rng.range(0.7, 1.3)
        let inFormation = enemies.indices.filter { enemies[$0].alive && enemies[$0].inFormation }
        guard !inFormation.isEmpty else { return }
        let leader = inFormation[Int(rng.next() % UInt64(inFormation.count))]
        if enemies[leader].kind == .carrier && !cannon.dualShip && cannon.alive && lives > 0
            && !enemies.contains(where: { $0.alive && ($0.isBeaming || $0.beamHover) }) && rng.chance(0.55) {
            startBeamDive(leader)
            return
        }
        startDive(leader)
        // Carriers bring up to two escorts from the row below.
        if enemies[leader].kind == .carrier {
            let col = enemies[leader].col
            var escorts = 0
            for j in inFormation where j != leader && escorts < 2 && enemies[j].row == 1 && abs(enemies[j].col - col) <= 1 {
                startDive(j, delay: 0.1 * Double(escorts + 1), follow: enemies[leader].position)
                escorts += 1
            }
        }
    }

    private func startBeamDive(_ i: Int) {
        var e = enemies[i]
        let p = e.position
        let side: Double = p.x < Game.width / 2 ? -1 : 1
        let hoverX = clamp(cannon.x + rng.range(-60, 60), 90, Game.width - 90)
        let hover = Vec2(hoverX, 270)
        let loopEnd = p + Vec2(side * 65, -20)
        e.path = FlightPath([
            Bezier(p0: p, p1: p + Vec2(0, 55), p2: p + Vec2(side * 75, 65), p3: loopEnd),
            Bezier(p0: loopEnd, p1: loopEnd + Vec2(0, -140), p2: Vec2(hoverX, 390), p3: hover)
        ])
        e.s = 0
        e.beamHover = true
        e.mode = .diving
        e.speed = 250 + 8 * Double(min(stage, 12))
        e.shotsLeft = 0
        enemies[i] = e
        events.append(.dive(p))
    }

    private func startDive(_ i: Int, delay: Double = 0, follow: Vec2? = nil) {
        var e = enemies[i]
        let p = e.position
        let side: Double = p.x < Game.width / 2 ? -1 : 1
        let aimX = clamp(cannon.x + rng.range(-70, 70), 40, Game.width - 40)
        let offset = follow.map { p - $0 } ?? .zero
        let loopEnd = p + Vec2(side * 70, -10)
        let path = FlightPath([
            Bezier(p0: p, p1: p + Vec2(0, 60), p2: p + Vec2(side * 80, 70), p3: loopEnd),
            Bezier(p0: loopEnd, p1: loopEnd + Vec2(0, -140), p2: Vec2(aimX + offset.x - side * 120, 330),
                   p3: Vec2(aimX + offset.x, 170)),
            Bezier(p0: Vec2(aimX + offset.x, 170), p1: Vec2(aimX + offset.x, 70),
                   p2: Vec2(aimX + offset.x + side * 90, 10), p3: Vec2(aimX + offset.x + side * 120, -60))
        ])
        e.path = path
        e.s = -delay * 300
        e.beamHover = false
        e.mode = .diving
        e.speed = (e.kind == .carrier ? 270 : 320) + 10 * Double(min(stage, 12))
        e.shotsLeft = stage == 1 ? 1 : (stage < 5 ? 2 : 3)
        e.fireClock = rng.range(0.1, 0.6)
        enemies[i] = e
        events.append(.dive(p))
    }

    private func updateBolts(dt: Double) {
        for i in bolts.indices { bolts[i].position += bolts[i].velocity * dt }
        bolts.removeAll { $0.position.y > Game.height + 20 }
        for i in enemyBolts.indices { enemyBolts[i].position += enemyBolts[i].velocity * dt }
        enemyBolts.removeAll { $0.position.y < -20 || $0.position.x < -20 || $0.position.x > Game.width + 20 }
        for i in capsules.indices { capsules[i].position.y -= 110 * dt }
        capsules.removeAll { $0.position.y < -20 }
    }

    private func checkHits() {
        // Player bolts against enemies
        var bi = 0
        while bi < bolts.count {
            let b = bolts[bi]
            var hitIndex: Int?
            for j in enemies.indices where enemies[j].alive {
                if case .waiting = enemies[j].mode { continue }
                if enemies[j].position.distance(to: b.position) < enemies[j].radius + 4 { hitIndex = j; break }
            }
            if let j = hitIndex {
                bolts.remove(at: bi)
                hitEnemy(j)
            } else {
                bi += 1
            }
        }
        guard cannon.alive else { return }
        let cp = cannon.position
        // Capsules
        capsules.removeAll { c in
            if c.position.distance(to: cp) < 28 {
                if c.kind == .twin { cannon.twinTime = 20 } else { cannon.shieldTime = 15 }
                events.append(.capsuleCollected(c.kind))
                addScore(250, at: c.position)
                return true
            }
            return false
        }
        // Enemy bolts and rammers
        guard cannon.invulnTime <= 0 else { return }
        let hitX = cannon.dualShip ? 28.0 : 16.0
        var hit = false
        enemyBolts.removeAll { b in
            if abs(b.position.x - cp.x) < hitX && abs(b.position.y - cp.y) < 16 { hit = true; return true }
            return false
        }
        if !isChallenge {
            for j in enemies.indices where enemies[j].alive && enemies[j].isDiving {
                let ramR = enemies[j].radius + (cannon.dualShip ? 24.0 : 14.0)
                if enemies[j].position.distance(to: cp) < ramR {
                    hit = true
                    hitEnemy(j, rammed: true)
                }
            }
        }
        if hit {
            if cannon.shieldTime > 0 {
                cannon.shieldTime = 0
                events.append(.shieldHit(cp))
            } else if cannon.dualShip {
                cannon.dualShip = false
                cannon.invulnTime = 1.4
                events.append(.dualShipHit(cp))
            } else {
                killCannon()
            }
        }
    }

    private func hitEnemy(_ j: Int, rammed: Bool = false) {
        var e = enemies[j]
        hits += 1
        e.health -= rammed ? 99 : 1
        if e.health > 0 {
            e.flash = 0.25
            enemies[j] = e
            events.append(.enemyHit(e.position, e.kind))
            return
        }
        e.alive = false
        enemies[j] = e
        let diving = e.isDiving
        events.append(.enemyDestroyed(e.position, e.kind, diving: diving))
        if isChallenge {
            challengeHits += 1
            addScore(100, at: e.position)
            return
        }
        addScore(diving ? e.kind.divePoints : e.kind.formationPoints, at: e.position)
        if e.kind == .splitter && diving {
            events.append(.split(e.position))
            for k in -1...1 {
                var s = Enemy(kind: .shard, row: -1, col: -1, position: e.position, mode: .free, path: nil, speed: 0, health: 1)
                s.velocity = Vec2(Double(k) * 120, -260)
                s.heading = s.velocity.angle
                enemies.append(s)
            }
        }
        if e.kind == .carrier && (diving || rng.chance(0.3)) {
            capsules.append(Capsule(position: e.position, kind: rng.chance(0.5) ? .twin : .shield))
            events.append(.capsuleDropped(e.position))
        }
    }

    private func killCannon() {
        cannon.alive = false
        cannon.twinTime = 0
        cannon.dualShip = false
        events.append(.cannonDestroyed(cannon.position))
        enemyBolts.removeAll()
        phase = .dying
        phaseTime = 0
    }

    private func afterDeath() {
        if lives <= 0 {
            phase = .gameOver
            phaseTime = 0
            events.append(.gameOver)
            return
        }
        lives -= 1
        cannon = Cannon()
        phase = .playing
        phaseTime = 0
        diveClock = 2.5
    }

    private func clearStage() {
        var bonus = 0
        if isChallenge {
            bonus = challengeHits == 40 ? 10_000 : challengeHits * 100
            if challengeHits == 40 { addScore(bonus - 4000, at: Vec2(Game.width / 2, 400)) }
        }
        events.append(.stageCleared(stage, hits: challengeHits, bonus: bonus))
        phase = .stageClear
        phaseTime = 0
        enemyBolts.removeAll()
    }

    private func addScore(_ points: Int, at p: Vec2) {
        guard points > 0 else { return }
        score += points
        events.append(.scored(p, points))
        while score >= nextExtra {
            nextExtra += nextExtra < 70_000 ? 50_000 : 70_000
            lives += 1
            events.append(.extraLife)
        }
    }

    // MARK: Test and screenshot hooks

    public func debugSkipEntry() {
        for i in enemies.indices {
            enemies[i].position = slotPosition(row: enemies[i].row, col: enemies[i].col)
            enemies[i].mode = isChallenge ? .passing : .formation
        }
        formationTime = 0.001
        phase = .playing
        phaseTime = 0
    }

    public func debugDive(count: Int) {
        let idx = enemies.indices.filter { enemies[$0].inFormation }
        for i in idx.prefix(count) { startDive(i) }
    }

    public func debugKillAll() {
        for i in enemies.indices { enemies[i].alive = false }
    }

    public func debugSetCannon(x: Double) { cannon.x = x }

    public func debugGiveTwin() { cannon.twinTime = 20 }

    public func debugStartBeam() {
        guard let i = enemies.firstIndex(where: { $0.alive && $0.kind == .carrier }) else { return }
        enemies[i].position = Vec2(cannon.x, 270)
        enemies[i].heading = Double.pi / 2
        enemies[i].beamHover = false
        enemies[i].mode = .beaming(0.5)
    }
}

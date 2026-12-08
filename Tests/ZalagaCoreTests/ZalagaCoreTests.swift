import XCTest
@testable import ZalagaCore

final class PathTests: XCTestCase {
    func testPathEndpointsAndLength() {
        let p = Game.routeTopSwoop
        XCTAssertEqual(p.point(at: 0).x, 250, accuracy: 1e-6)
        XCTAssertGreaterThan(p.total, 400)
        let end = p.point(at: p.total + 50)
        XCTAssertEqual(end.x, p.segments.last!.p3.x, accuracy: 1e-6)
    }

    func testMirror() {
        let m = Game.routeLowSweep.mirrored(width: Game.width)
        XCTAssertEqual(m.point(at: 0).x, Game.width + 40, accuracy: 1e-6)
    }
}

final class GameTests: XCTestCase {
    func run(_ g: Game, seconds: Double, input: InputState = InputState()) {
        var t = 0.0
        while t < seconds { g.step(input, dt: 1.0 / 120); t += 1.0 / 120 }
    }

    func testFirstStageHasFortyInvaders() {
        let g = Game(seed: 1)
        XCTAssertEqual(g.enemies.count, 40)
        XCTAssertEqual(g.enemies.filter { $0.kind == .carrier }.count, 4)
    }

    func testSquadronsSettleIntoFormation() {
        let g = Game(seed: 1)
        run(g, seconds: 30)
        XCTAssertGreaterThan(g.formationTime, 0, "everyone should reach their slot")
    }

    func testCannonFiresAndMoves() {
        let g = Game(seed: 1)
        run(g, seconds: 2)
        let x0 = g.cannon.x
        g.step(InputState(moveX: 1, fire: true), dt: 1.0 / 120)
        run(g, seconds: 0.3, input: InputState(moveX: 1))
        XCTAssertGreaterThan(g.cannon.x, x0)
        XCTAssertGreaterThan(g.shotsFired, 0)
    }

    func testShootingFormationScores() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        let target = g.enemies.first { $0.kind == .skitter && $0.row == 4 }!
        g.debugSetCannon(x: target.position.x)
        run(g, seconds: 1.2, input: InputState(fire: true))
        XCTAssertGreaterThan(g.score, 0)
    }

    func testCarrierTakesTwoHits() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        // Clear the rows below a carrier so bolts reach it.
        let carrier = g.enemies.first { $0.kind == .carrier }!
        g.debugSetCannon(x: carrier.position.x)
        var hits = 0, kills = 0
        for _ in 0..<(120 * 6) {
            g.step(InputState(fire: true), dt: 1.0 / 120)
            for e in g.drainEvents() {
                if case .enemyHit(_, .carrier) = e { hits += 1 }
                if case .enemyDestroyed(_, .carrier, _) = e { kills += 1 }
            }
            if kills > 0 { break }
        }
        XCTAssertEqual(hits, 1, "first hit only damages a carrier")
        XCTAssertEqual(kills, 1)
    }

    func testDivesHappen() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        g.debugDive(count: 3)
        XCTAssertEqual(g.enemies.filter { $0.isDiving }.count, 3)
    }

    func testClearingStageAdvances() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        g.debugKillAll()
        run(g, seconds: 3)
        XCTAssertEqual(g.stage, 2)
    }

    func testStageThreeIsChallenge() {
        let g = Game(seed: 1, startStage: 3)
        XCTAssertTrue(g.isChallenge)
        XCTAssertEqual(g.enemies.count, 40)
        var t = 0.0
        while t < 40 && g.stage == 3 { g.step(InputState(), dt: 1.0 / 120); t += 1.0 / 120 }
        XCTAssertEqual(g.stage, 4, "challenge flyers leave and the stage ends")
        XCTAssertEqual(g.lives, 3, "nobody shoots in a challenge stage")
    }

    func testQueenTractorBeamBuddyBoxesIntoDualShip() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        let livesBefore = g.lives
        g.debugStartBeam()
        run(g, seconds: 0.1)
        XCTAssertTrue(g.cannon.dualShip)
        XCTAssertEqual(g.lives, livesBefore - 1)
        g.step(InputState(fire: true), dt: 1.0 / 120)
        XCTAssertEqual(g.bolts.count, 2, "dual ship fires parallel twin bolts")
    }

    func testDualShipAbsorbsHitLosingOneShip() {
        let g = Game(seed: 1)
        g.debugSkipEntry()
        g.debugStartBeam()
        run(g, seconds: 1.5)
        XCTAssertTrue(g.cannon.dualShip)
        g.debugDive(count: 1)
        var absorbed = false
        for _ in 0..<(120 * 5) {
            if let diver = g.enemies.first(where: { $0.alive && $0.isDiving }) {
                g.debugSetCannon(x: diver.position.x)
            }
            g.step(InputState(), dt: 1.0 / 120)
            if !g.cannon.dualShip {
                absorbed = true
                break
            }
        }
        XCTAssertTrue(absorbed)
        XCTAssertTrue(g.cannon.alive)
        XCTAssertEqual(g.phase, .playing)
    }
}

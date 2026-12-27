import AppleShims
import ZalagaCore

/// What the page and the tests ask of this game (see BBCGameKit/Web/Sources/Game/WebMain.swift).
extension WebGame {
    /// True while initials are being typed, when the number keys are letters of a name and not function keys.
    var isTyping: Bool { scene.screen == .initials }

    func testState(_ which: Int32) -> Double {
        let g = scene.currentGame
        switch which {
        case 0: return Double(g?.score ?? 0)
        case 1: return Double(g?.lives ?? 0)
        case 2: return Double(g?.stage ?? 0)
        case 3: return Double(g?.enemies.filter(\.alive).count ?? 0)
        case 4:
            switch scene.screen {
            case .title: return 0
            case .initials: return 2
            case .playing, .paused: return g?.phase == .gameOver ? 3 : 1
            }
        case 6: return scene.screen == .paused ? 1 : 0
        default: return g?.cannon.x ?? 0
        }
    }

    /// 0 clears the wave, 1 gives the twin cannon, 2 sends down that many divers, 3 starts a tractor beam.
    func testSet(_ which: Int32, _ value: Int) {
        switch which {
        case 0: scene.currentGame?.debugKillAll()
        case 1: scene.currentGame?.debugGiveTwin()
        case 2: scene.currentGame?.debugDive(count: value)
        default: scene.currentGame?.debugStartBeam()
        }
    }
}

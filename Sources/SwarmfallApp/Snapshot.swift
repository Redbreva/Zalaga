import AppKit
import ImageIO
import Metal
import SwarmfallCore
import UniformTypeIdentifiers

/// Renders staged scenes to PNG files without opening a window (`SwarmfallApp --snapshot <dir>`).
enum Snapshot {
    static func run(outputDirectory: String) {
        guard let device = MTLCreateSystemDefaultDevice(), let renderer = Renderer(device: device) else {
            print("snapshot: no Metal device")
            return
        }
        let dir = URL(fileURLWithPath: outputDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let audio = AudioEngine()
        audio.masterMuted = true
        let input = InputManager()
        let scene = GameScene(renderer: renderer, audio: audio, input: input)
        let points = CGSize(width: 1440, height: 900)
        let px = (w: 1920, h: 1200)
        scene.debugSetView(points, pixelHeight: CGFloat(px.h))
        let frame = FrameData()

        func shoot(_ name: String) {
            scene.buildFrame(frame)
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: renderer.outputFormat, width: px.w, height: px.h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: d), let cb = renderer.queue.makeCommandBuffer() else { return }
            renderer.render(frame, to: tex, commandBuffer: cb)
            cb.commit()
            cb.waitUntilCompleted()
            var bytes = [UInt8](repeating: 0, count: px.w * px.h * 4)
            tex.getBytes(&bytes, bytesPerRow: px.w * 4, from: MTLRegionMake2D(0, 0, px.w, px.h), mipmapLevel: 0)
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
            guard let ctx = CGContext(data: &bytes, width: px.w, height: px.h, bitsPerComponent: 8, bytesPerRow: px.w * 4, space: cs,
                                      bitmapInfo: info), let img = ctx.makeImage() else { return }
            let url = dir.appendingPathComponent(name + ".png")
            if let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
                CGImageDestinationAddImage(dest, img, nil)
                CGImageDestinationFinalize(dest)
            }
            print("wrote \(url.path)")
        }

        scene.debugAdvanceTitle(2.5)
        shoot("00_title")
        scene.debugAdvanceTitle(8)
        shoot("01_title_scores")

        // Squadrons arriving
        scene.startGame()
        scene.debugPump(input: InputState(), seconds: 6.5)
        shoot("02_entry")
        // Formation with dives and fire
        if let g = scene.currentGame {
            g.debugSkipEntry()
            scene.debugPump(input: InputState(), seconds: 2)
            g.debugDive(count: 4)
            g.debugGiveTwin()
            scene.debugPump(input: InputState(moveX: 0.4, fire: true), seconds: 1.3)
            shoot("03_dive_attack")
            scene.debugPump(input: InputState(moveX: -0.5, fire: true), seconds: 0.9)
            shoot("04_combat")
        }
        // Challenge stage
        let challenge = Game(seed: 5, startStage: 3)
        _ = challenge
        scene.startGame()
        scene.debugPump(input: InputState(), seconds: 0.1)
        scene.displayMode = .crt
        scene.debugPump(input: InputState(fire: true), seconds: 5)
        shoot("10_crt")
        scene.displayMode = .micro
        shoot("11_micro")
        scene.displayMode = .modern
        scene.debugSetScreen(.paused)
        shoot("12_pause")
    }
}

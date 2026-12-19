import AppKit
import SpriteKit

/// Hidden debug flag: `--scene-shot <mood> out.png` renders one mood scene offscreen and exits.
enum DebugShots {
    @MainActor static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--scene-shot"), i + 2 < args.count,
              let mood = Mood(rawValue: args[i + 1]) else { return }
        let out = args[i + 2]
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let scene = MoodScene.make(mood, accents: [NSColor(srgbRed: 0.85, green: 0.3, blue: 0.45, alpha: 1),
                                                   NSColor(srgbRed: 0.4, green: 0.3, blue: 0.85, alpha: 1)])
        view.presentScene(scene)
        RunLoop.main.run(until: Date().addingTimeInterval(2))
        if let texture = view.texture(from: scene, crop: CGRect(x: 0, y: 0, width: 1920, height: 1080)) {
            let rep = NSBitmapImageRep(cgImage: texture.cgImage())
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: out))
            print("wrote \(out)")
        } else { print("no texture") }
        exit(0)
    }
}

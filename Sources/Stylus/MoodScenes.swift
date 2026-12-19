import SpriteKit
import SwiftUI

/// Base for the cinematic mood scenes. Built at 1920×1080 and scaled to fill the window.
/// Layers are stacked far → near with haze and blur on distant ones, and a slow camera
/// push gives the whole scene a breathing, filmed feel.
class MoodScene: SKScene {
    static let W: CGFloat = 1920
    static let H: CGFloat = 1080
    var W: CGFloat { Self.W }
    var H: CGFloat { Self.H }

    let accents: [NSColor]
    let cam = SKCameraNode()
    private var built = false

    var playing = true {
        didSet { speed = playing ? 1 : 0.2 }
    }

    init(accents: [NSColor]) {
        self.accents = accents.isEmpty ? [rgb(0.5, 0.4, 0.9)] : accents
        super.init(size: CGSize(width: Self.W, height: Self.H))
        scaleMode = .aspectFill
        backgroundColor = .black
        anchorPoint = .zero
        cam.position = CGPoint(x: Self.W / 2, y: Self.H / 2)
        addChild(cam)
        camera = cam
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        guard !built else { return }
        built = true
        build()
        let steps: [SKAction] = [.scale(to: 0.93, duration: 16), .moveBy(x: 34, y: 14, duration: 16),
                                 .scale(to: 0.985, duration: 16), .moveBy(x: -34, y: -14, duration: 16)]
        steps.forEach { $0.timingMode = .easeInEaseOut }
        let push = SKAction.sequence([.group([steps[0], steps[1]]), .group([steps[2], steps[3]])])
        cam.setScale(0.985)
        cam.run(.repeatForever(push))
    }

    func build() {}

    private var lastLog = 0.0
    override func update(_ currentTime: TimeInterval) {
        guard ProcessInfo.processInfo.environment["STYLUS_DEBUG"] != nil, currentTime - lastLog > 2 else { return }
        lastLog = currentTime
        NSLog("%@", "scene \(size) view \(view?.bounds.size ?? .zero) cam \(cam.xScale) \(cam.position) mode \(scaleMode.rawValue) paused \(isPaused) speed \(speed)"); _ = (size, "view", view?.bounds.size ?? .zero, "cam", cam.xScale, cam.position, "mode", scaleMode.rawValue)
    }

    func accent(_ i: Int) -> NSColor { accents[i % accents.count] }

    // MARK: Building blocks

    @discardableResult
    func sky(_ colors: [NSColor], _ locations: [CGFloat]? = nil) -> SKSpriteNode {
        let t = Tex.texture(8, 512) { ctx in Tex.linear(ctx, colors, locations, from: .zero, to: CGPoint(x: 0, y: 512)) }
        let node = SKSpriteNode(texture: t, size: CGSize(width: W + 600, height: H + 400))
        node.position = CGPoint(x: W / 2, y: H / 2)
        node.zPosition = -100
        addChild(node)
        return node
    }

    @discardableResult
    func glow(_ color: NSColor, size: CGFloat, at p: CGPoint, alpha: CGFloat, z: CGFloat, stretch: CGFloat = 1,
              texture: SKTexture = Tex.glow()) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture, size: CGSize(width: size * stretch, height: size))
        node.color = color
        node.colorBlendFactor = 1
        node.blendMode = .add
        node.alpha = alpha
        node.position = p
        node.zPosition = z
        addChild(node)
        return node
    }

    /// A seamlessly scrolling strip (parallax). `period` is seconds per screen width.
    @discardableResult
    func scroller(_ texture: SKTexture, y: CGFloat, height: CGFloat? = nil, period: Double, z: CGFloat,
                  alpha: CGFloat = 1, color: NSColor? = nil, blend: SKBlendMode = .alpha, flipped: Bool = false) -> SKNode {
        let node = SKNode()
        node.zPosition = z
        node.alpha = alpha
        let h = height ?? texture.size().height
        for i in -1...1 {
            let sprite = SKSpriteNode(texture: texture, size: CGSize(width: W + 2, height: h))
            sprite.anchorPoint = .zero
            sprite.position = CGPoint(x: CGFloat(i) * W, y: 0)
            sprite.blendMode = blend
            if flipped { sprite.yScale = -1 }
            if let color { sprite.color = color; sprite.colorBlendFactor = 1 }
            node.addChild(sprite)
        }
        node.position = CGPoint(x: 0, y: y)
        if period > 0 {
            node.run(.repeatForever(.sequence([.moveBy(x: -W, y: 0, duration: period), .moveBy(x: W, y: 0, duration: 0)])))
        }
        addChild(node)
        return node
    }

    @discardableResult
    func sprite(_ texture: SKTexture, at p: CGPoint, anchor: CGPoint = CGPoint(x: 0.5, y: 0), scale: CGFloat = 1,
                z: CGFloat, color: NSColor? = nil, alpha: CGFloat = 1, blend: SKBlendMode = .alpha) -> SKSpriteNode {
        let node = SKSpriteNode(texture: texture)
        node.anchorPoint = anchor
        node.position = p
        node.setScale(scale)
        node.zPosition = z
        node.alpha = alpha
        node.blendMode = blend
        if let color { node.color = color; node.colorBlendFactor = 1 }
        addChild(node)
        return node
    }

    struct Emit {
        var texture = Tex.glow(64)
        var birthRate: CGFloat = 10
        var lifetime: CGFloat = 6
        var lifetimeRange: CGFloat = 2
        var position = CGPoint.zero
        var range = CGVector.zero
        var angle: CGFloat = .pi / 2
        var angleRange: CGFloat = 0
        var speed: CGFloat = 40
        var speedRange: CGFloat = 20
        var accel = CGVector.zero
        var alpha: CGFloat = 0.8
        var alphaRange: CGFloat = 0.2
        var alphaSpeed: CGFloat = -0.1
        var scale: CGFloat = 0.3
        var scaleRange: CGFloat = 0.1
        var scaleSpeed: CGFloat = 0
        var rotation: CGFloat = 0
        var rotationRange: CGFloat = 0
        var spin: CGFloat = 0
        var color = NSColor.white
        var blend = SKBlendMode.add
        var z: CGFloat = 0
        var fadeIn = false
    }

    @discardableResult
    func emitter(_ e: Emit) -> SKEmitterNode {
        let node = SKEmitterNode()
        node.particleTexture = e.texture
        node.particleBirthRate = e.birthRate
        node.particleLifetime = e.lifetime
        node.particleLifetimeRange = e.lifetimeRange
        node.position = e.position
        node.particlePositionRange = e.range
        node.emissionAngle = e.angle
        node.emissionAngleRange = e.angleRange
        node.particleSpeed = e.speed
        node.particleSpeedRange = e.speedRange
        node.xAcceleration = e.accel.dx
        node.yAcceleration = e.accel.dy
        node.particleAlpha = e.alpha
        node.particleAlphaRange = e.alphaRange
        node.particleAlphaSpeed = e.alphaSpeed
        node.particleScale = e.scale
        node.particleScaleRange = e.scaleRange
        node.particleScaleSpeed = e.scaleSpeed
        node.particleRotation = e.rotation
        node.particleRotationRange = e.rotationRange
        node.particleRotationSpeed = e.spin
        node.particleColor = e.color
        node.particleColorBlendFactor = 1
        node.particleBlendMode = e.blend
        node.zPosition = e.z
        if e.fadeIn {
            let seq = SKKeyframeSequence(keyframeValues: [0, e.alpha, e.alpha, 0] as [NSNumber], times: [0, 0.15, 0.7, 1])
            node.particleAlphaSequence = seq
        }
        addChild(node)
        node.advanceSimulationTime(Double(e.lifetime))
        return node
    }

    func twinkle(_ node: SKNode, low: CGFloat, high: CGFloat, period: ClosedRange<Double>) {
        let d = Double.random(in: period)
        let a = SKAction.fadeAlpha(to: low, duration: d)
        let b = SKAction.fadeAlpha(to: high, duration: d * .random(in: 0.7...1.3))
        a.timingMode = .easeInEaseOut
        b.timingMode = .easeInEaseOut
        node.run(.sequence([.wait(forDuration: .random(in: 0...d)), .repeatForever(.sequence([a, b]))]))
    }

    func sway(_ node: SKNode, angle: CGFloat, period: Double) {
        let a = SKAction.rotate(toAngle: angle, duration: period / 2)
        let b = SKAction.rotate(toAngle: -angle, duration: period / 2)
        a.timingMode = .easeInEaseOut
        b.timingMode = .easeInEaseOut
        node.run(.repeatForever(.sequence([a, b])))
    }

    func bob(_ node: SKNode, dy: CGFloat, period: Double) {
        let a = SKAction.moveBy(x: 0, y: dy, duration: period / 2)
        a.timingMode = .easeInEaseOut
        node.run(.repeatForever(.sequence([a, a.reversed()])))
    }

    /// Repeats `make` at random intervals (shooting stars, birds, lightning).
    func every(_ range: ClosedRange<Double>, _ make: @escaping () -> Void) {
        run(.repeatForever(.sequence([.wait(forDuration: range.lowerBound, withRange: range.upperBound - range.lowerBound),
                                      .run(make)])))
    }

    // MARK: Factory

    static func make(_ mood: Mood, accents: [NSColor]) -> MoodScene {
        switch mood {
        case .roadTrip: return RoadTripScene(accents: accents)
        case .romance: return RomanceScene(accents: accents)
        case .monsoon: return MonsoonScene(accents: accents)
        case .festival: return FestivalScene(accents: accents)
        case .devotion: return DevotionScene(accents: accents)
        case .starryNight: return StarryNightScene(accents: accents)
        }
    }
}

// MARK: - Road trip: dusk drive through the hills

final class RoadTripScene: MoodScene {
    override func build() {
        let a = accent(0)
        let horizon = mix(rgb(1, 0.66, 0.4), a, 0.2)
        sky([horizon, mix(rgb(0.93, 0.4, 0.45), a, 0.25), mix(rgb(0.36, 0.2, 0.48), a, 0.2), rgb(0.05, 0.05, 0.16)],
            [0.22, 0.42, 0.68, 1])

        // Low sun, and its light spilling across the sky.
        glow(rgb(1, 0.6, 0.35), size: 1500, at: CGPoint(x: 1320, y: 420), alpha: 0.55, z: -90, stretch: 1.6)
        let sun = sprite(Tex.disc(), at: CGPoint(x: 1320, y: 420), anchor: CGPoint(x: 0.5, y: 0.5), scale: 1.9,
                         z: -89, color: rgb(1, 0.86, 0.62))
        bob(sun, dy: -12, period: 30)

        // A few early stars at the top.
        for _ in 0..<70 {
            let s = sprite(Tex.disc(16), at: CGPoint(x: .random(in: 0...W), y: .random(in: 820...1180)),
                           anchor: CGPoint(x: 0.5, y: 0.5), scale: .random(in: 0.15...0.35), z: -95, alpha: 0.6)
            twinkle(s, low: 0.1, high: 0.8, period: 1.5...4)
        }

        scroller(Tex.clouds(seed: 3), y: 520, period: 260, z: -80, alpha: 0.45, color: rgb(1, 0.72, 0.7))
        scroller(Tex.clouds(seed: 8, height: 300), y: 690, period: 190, z: -79, alpha: 0.3, color: rgb(0.95, 0.6, 0.75))

        let far = mix(rgb(0.55, 0.38, 0.6), a, 0.15)
        scroller(Tex.ridge(height: 560, base: 330, waves: [(2, 110), (5, 46), (13, 16)], seed: 1,
                           top: far, bottom: mix(far, horizon, 0.45), blur: 3),
                 y: 170, period: 170, z: -60)
        glow(horizon, size: 500, at: CGPoint(x: W / 2, y: 330), alpha: 0.35, z: -55, stretch: 5)

        let mid = mix(rgb(0.24, 0.16, 0.34), a, 0.12)
        scroller(Tex.ridge(height: 440, base: 200, waves: [(3, 80), (7, 34), (17, 10)], seed: 2,
                           top: mid, bottom: mix(mid, .black, 0.3), trees: 34, blur: 1.2),
                 y: 150, period: 80, z: -50)
        glow(rgb(1, 0.6, 0.5), size: 300, at: CGPoint(x: W / 2, y: 250), alpha: 0.18, z: -45, stretch: 7)

        let near = rgb(0.08, 0.05, 0.1)
        scroller(Tex.ridge(height: 300, base: 120, waves: [(2, 34), (6, 20), (19, 6)], seed: 4,
                           top: near, bottom: .black, trees: 70),
                 y: 140, period: 34, z: -40)

        // The road.
        let road = SKSpriteNode(texture: Tex.texture(8, 256) { ctx in
            Tex.linear(ctx, [rgb(0.02, 0.02, 0.03), rgb(0.08, 0.06, 0.09), rgb(0.16, 0.1, 0.12)], [0, 0.85, 1],
                       from: .zero, to: CGPoint(x: 0, y: 256))
        }, size: CGSize(width: W + 600, height: 190))
        road.anchorPoint = CGPoint(x: 0.5, y: 0)
        road.position = CGPoint(x: W / 2, y: -40)
        road.zPosition = -30
        addChild(road)
        scroller(Tex.dashes(), y: 52, height: 7, period: 1.1, z: -29, alpha: 0.7)
        scroller(Tex.rect(4, 4), y: 146, height: 3, period: 0, z: -29, alpha: 0.35, color: rgb(1, 0.75, 0.6))

        // The car: body, spinning wheels, headlight beam and tail light.
        let car = SKNode()
        car.position = CGPoint(x: 1020, y: 64)
        car.zPosition = -20
        addChild(car)
        let shadow = SKSpriteNode(texture: Tex.glow(), size: CGSize(width: 480, height: 50))
        shadow.color = .black
        shadow.colorBlendFactor = 1
        shadow.alpha = 0.8
        shadow.position = CGPoint(x: 210, y: 18)
        car.addChild(shadow)
        let body = SKNode()
        car.addChild(body)
        let shell = SKSpriteNode(texture: Tex.car(body: mix(rgb(0.1, 0.08, 0.12), a, 0.25),
                                                  rim: rgb(1, 0.7, 0.5), window: rgb(1, 0.62, 0.5)))
        shell.anchorPoint = .zero
        body.addChild(shell)
        for x: CGFloat in [98, 320] {
            let wheel = SKSpriteNode(texture: Tex.wheel(), size: CGSize(width: 76, height: 76))
            wheel.position = CGPoint(x: x, y: 20)
            wheel.zPosition = 1
            wheel.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 0.42)))
            car.addChild(wheel)
        }
        let beam = SKSpriteNode(texture: Tex.headlightBeam(), size: CGSize(width: 760, height: 260))
        beam.anchorPoint = CGPoint(x: 0, y: 0.5)
        beam.position = CGPoint(x: 404, y: 54)
        beam.blendMode = .add
        beam.color = rgb(1, 0.92, 0.75)
        beam.colorBlendFactor = 1
        beam.alpha = 0.5
        body.addChild(beam)
        twinkle(beam, low: 0.42, high: 0.55, period: 0.2...0.5)
        let head = SKSpriteNode(texture: Tex.glow(), size: CGSize(width: 90, height: 60))
        head.position = CGPoint(x: 404, y: 56)
        head.blendMode = .add
        head.color = rgb(1, 0.95, 0.8)
        head.colorBlendFactor = 1
        body.addChild(head)
        let tail = SKSpriteNode(texture: Tex.glow(), size: CGSize(width: 110, height: 70))
        tail.position = CGPoint(x: 16, y: 54)
        tail.blendMode = .add
        tail.color = rgb(1, 0.15, 0.12)
        tail.colorBlendFactor = 1
        body.addChild(tail)
        // Road bumps.
        body.run(.repeatForever(.sequence([
            .moveBy(x: 0, y: 2.5, duration: 0.16), .moveBy(x: 0, y: -2.5, duration: 0.2),
            .wait(forDuration: 0.3, withRange: 0.5)
        ])))
        car.run(.repeatForever(.sequence([
            .moveBy(x: 60, y: 0, duration: 9), .moveBy(x: -60, y: 0, duration: 11)
        ])))

        // Roadside poles and wires rushing past in the foreground.
        scroller(Tex.poles(), y: 30, period: 4.2, z: -10, alpha: 0.9)

        emitter(Emit(texture: Tex.glow(64), birthRate: 3, lifetime: 10, position: CGPoint(x: W / 2, y: 260),
                     range: CGVector(dx: W, dy: 300), angle: .pi, angleRange: 0.6, speed: 60, speedRange: 40,
                     alpha: 0.5, alphaSpeed: -0.04, scale: 0.12, scaleRange: 0.08, color: rgb(1, 0.8, 0.5), z: -15,
                     fadeIn: true))

        every(9...18) { [weak self] in self?.flyBirds() }
    }

    private func flyBirds() {
        let birds = sprite(Tex.birds(), at: CGPoint(x: W + 150, y: .random(in: 620...860)),
                           anchor: CGPoint(x: 0.5, y: 0.5), scale: .random(in: 0.4...0.7), z: -70,
                           color: rgb(0.2, 0.1, 0.2), alpha: 0.8)
        birds.run(.sequence([.group([.moveBy(x: -W - 400, y: .random(in: -60...80), duration: 26),
                                     .repeat(.sequence([.scaleY(to: 0.6, duration: 0.3), .scaleY(to: 1, duration: 0.3)]), count: 44)]),
                             .removeFromParent()]))
    }
}

// MARK: - Romance: a couple on a hill under string lights

final class RomanceScene: MoodScene {
    override func build() {
        let a = accent(0), b = accent(1)
        sky([mix(rgb(1, 0.62, 0.62), a, 0.2), mix(rgb(0.85, 0.36, 0.6), a, 0.25), mix(rgb(0.33, 0.16, 0.45), b, 0.2),
             rgb(0.08, 0.05, 0.16)], [0.2, 0.42, 0.7, 1])

        glow(rgb(1, 0.75, 0.82), size: 1100, at: CGPoint(x: 1420, y: 760), alpha: 0.45, z: -90)
        let moon = sprite(Tex.disc(), at: CGPoint(x: 1420, y: 760), anchor: CGPoint(x: 0.5, y: 0.5), scale: 2.2,
                          z: -89, color: rgb(1, 0.93, 0.9))
        bob(moon, dy: 14, period: 24)

        // Colourful bokeh drifting through the air.
        let tints = accents + [rgb(1, 0.5, 0.7), rgb(1, 0.8, 0.5), rgb(0.7, 0.5, 1)]
        for i in 0..<36 {
            let g = glow(tints[i % tints.count], size: .random(in: 50...230),
                         at: CGPoint(x: .random(in: 0...W), y: .random(in: 300...H + 60)),
                         alpha: .random(in: 0.08...0.3), z: -85, texture: Tex.disc(64))
            g.run(.repeatForever(.sequence([.moveBy(x: .random(in: -60...60), y: .random(in: 30...90), duration: .random(in: 8...16)),
                                             .moveBy(x: .random(in: -60...60), y: .random(in: -90 ... -30), duration: .random(in: 8...16))])))
            twinkle(g, low: 0.05, high: g.alpha, period: 3...7)
        }

        scroller(Tex.clouds(seed: 21), y: 560, period: 320, z: -80, alpha: 0.3, color: rgb(1, 0.7, 0.85))
        scroller(Tex.ridge(height: 400, base: 230, waves: [(2, 60), (5, 24)], seed: 5,
                           top: mix(rgb(0.45, 0.22, 0.45), a, 0.15), bottom: rgb(0.6, 0.32, 0.5), blur: 3),
                 y: 100, period: 0, z: -60)
        glow(rgb(1, 0.6, 0.7), size: 380, at: CGPoint(x: W / 2, y: 330), alpha: 0.25, z: -55, stretch: 6)

        let dark = rgb(0.07, 0.03, 0.08)
        scroller(Tex.ridge(height: 300, base: 190, waves: [(1, 46), (3, 14)], seed: 6, top: dark, bottom: .black),
                 y: 0, period: 0, z: -40)

        let tree = sprite(Tex.tree(dark: dark), at: CGPoint(x: 470, y: 178), scale: 1.15, z: -38)
        sway(tree, angle: 0.006, period: 9)

        // String lights from the tree to a post.
        let post = SKSpriteNode(color: dark, size: CGSize(width: 10, height: 330))
        post.anchorPoint = CGPoint(x: 0.5, y: 0)
        post.position = CGPoint(x: 1290, y: 200)
        post.zPosition = -38
        addChild(post)
        let from = CGPoint(x: 650, y: 520), to = CGPoint(x: 1290, y: 520)
        let wire = CGMutablePath()
        wire.move(to: from)
        wire.addQuadCurve(to: to, control: CGPoint(x: 970, y: 380))
        let line = SKShapeNode(path: wire)
        line.strokeColor = dark
        line.lineWidth = 2
        line.zPosition = -37
        addChild(line)
        for i in 0...22 {
            let t = CGFloat(i) / 22
            let x = (1 - t) * (1 - t) * from.x + 2 * (1 - t) * t * 970 + t * t * to.x
            let y = (1 - t) * (1 - t) * from.y + 2 * (1 - t) * t * 380 + t * t * to.y
            let c = i % 3 == 0 ? rgb(1, 0.85, 0.55) : tints[i % tints.count]
            let bulb = glow(c, size: 46, at: CGPoint(x: x, y: y - 8), alpha: 0.9, z: -36)
            sprite(Tex.disc(16), at: CGPoint(x: x, y: y - 8), anchor: CGPoint(x: 0.5, y: 0.5), scale: 0.5, z: -35,
                   color: mix(c, .white, 0.6))
            twinkle(bulb, low: 0.45, high: 1, period: 0.8...2.4)
        }

        let couple = sprite(Tex.couple(dark: dark, accent: mix(a, rgb(1, 0.4, 0.5), 0.5)),
                            at: CGPoint(x: 960, y: 222), scale: 1.05, z: -34)
        couple.run(.repeatForever(.sequence([.scaleY(to: 1.065, duration: 2.4), .scaleY(to: 1.05, duration: 2.4)])))
        glow(rgb(1, 0.55, 0.65), size: 420, at: CGPoint(x: 960, y: 300), alpha: 0.22, z: -39)

        // Hearts rising from the bench, petals falling, fireflies in the grass.
        emitter(Emit(texture: Tex.heart(), birthRate: 0.9, lifetime: 7, position: CGPoint(x: 975, y: 360),
                     range: CGVector(dx: 60, dy: 10), angle: .pi / 2, angleRange: 0.5, speed: 50, speedRange: 20,
                     accel: CGVector(dx: 4, dy: 6), alpha: 0.9, alphaSpeed: -0.12, scale: 0.32, scaleRange: 0.15,
                     scaleSpeed: 0.03, rotationRange: 0.5, spin: 0.3, color: mix(rgb(1, 0.35, 0.5), a, 0.3), z: -33))
        emitter(Emit(texture: Tex.petal(), birthRate: 5, lifetime: 16, position: CGPoint(x: W / 2 + 200, y: H + 40),
                     range: CGVector(dx: W + 400, dy: 0), angle: -.pi / 2 - 0.3, angleRange: 0.4, speed: 70,
                     speedRange: 30, accel: CGVector(dx: -6, dy: -4), alpha: 0.85, alphaSpeed: -0.03, scale: 0.5,
                     scaleRange: 0.25, rotationRange: .pi, spin: 1.4, color: rgb(1, 0.68, 0.78), blend: .alpha, z: -20))
        emitter(Emit(texture: Tex.glow(64), birthRate: 5, lifetime: 7, position: CGPoint(x: W / 2, y: 160),
                     range: CGVector(dx: W, dy: 220), angleRange: .pi * 2, speed: 18, speedRange: 12,
                     alpha: 0.9, scale: 0.16, scaleRange: 0.08, color: rgb(1, 0.85, 0.5), z: -30, fadeIn: true))

        every(5...11) { [weak self] in self?.riseLantern() }
    }

    private func riseLantern() {
        let x = CGFloat.random(in: 200...(W - 200))
        let l = sprite(Tex.lantern(), at: CGPoint(x: x, y: 180), anchor: CGPoint(x: 0.5, y: 0.5),
                       scale: .random(in: 0.6...1.1), z: -70, color: rgb(1, 0.65, 0.35), blend: .add)
        l.alpha = 0
        l.run(.sequence([.group([.fadeAlpha(to: 0.95, duration: 3),
                                 .moveBy(x: .random(in: -200...200), y: H, duration: 34),
                                 .sequence([.wait(forDuration: 24), .fadeOut(withDuration: 10)])]),
                         .removeFromParent()]))
    }
}

// MARK: - Monsoon: rain on a city street at night

final class MonsoonScene: MoodScene {
    override func build() {
        let a = accent(0)
        sky([mix(rgb(0.2, 0.25, 0.32), a, 0.15), mix(rgb(0.1, 0.13, 0.2), a, 0.12), rgb(0.03, 0.04, 0.08)], [0.25, 0.55, 1])

        scroller(Tex.clouds(seed: 31, height: 420), y: 620, period: 220, z: -85, alpha: 0.4, color: rgb(0.5, 0.55, 0.65))
        scroller(Tex.clouds(seed: 34, height: 420), y: 760, period: 150, z: -84, alpha: 0.35, color: rgb(0.35, 0.4, 0.5))

        let flash = SKSpriteNode(color: rgb(0.75, 0.8, 1), size: CGSize(width: W + 600, height: H + 400))
        flash.position = CGPoint(x: W / 2, y: H / 2)
        flash.zPosition = -83
        flash.blendMode = .add
        flash.alpha = 0
        addChild(flash)
        every(7...16) {
            flash.run(.sequence([.fadeAlpha(to: 0.4, duration: 0.05), .fadeAlpha(to: 0.05, duration: 0.1),
                                 .fadeAlpha(to: 0.25, duration: 0.05), .fadeOut(withDuration: 0.6)]))
        }

        let building = rgb(0.06, 0.07, 0.1)
        scroller(Tex.skyline(seed: 2, building: rgb(0.14, 0.16, 0.22), warm: rgb(1, 0.8, 0.5), cool: rgb(0.6, 0.8, 1)),
                 y: 200, height: 460, period: 0, z: -70, alpha: 0.7)
        scroller(Tex.skyline(seed: 9, building: building, warm: rgb(1, 0.75, 0.45), cool: mix(rgb(0.5, 0.8, 1), a, 0.4)),
                 y: 170, period: 0, z: -60)
        glow(rgb(0.6, 0.65, 0.8), size: 360, at: CGPoint(x: W / 2, y: 260), alpha: 0.2, z: -58, stretch: 7)

        // Wet street with the city reflected in it.
        let street = SKSpriteNode(texture: Tex.texture(8, 256) { ctx in
            Tex.linear(ctx, [rgb(0.02, 0.02, 0.04), rgb(0.08, 0.09, 0.13)], from: .zero, to: CGPoint(x: 0, y: 256))
        }, size: CGSize(width: W + 600, height: 260))
        street.anchorPoint = CGPoint(x: 0.5, y: 0)
        street.position = CGPoint(x: W / 2, y: -90)
        street.zPosition = -50
        addChild(street)
        let reflection = scroller(Tex.skyline(seed: 9, building: building, warm: rgb(1, 0.75, 0.45), cool: rgb(0.5, 0.8, 1)),
                                  y: 170, height: 300, period: 0, z: -49, alpha: 0.22, blend: .add, flipped: true)
        reflection.run(.repeatForever(.sequence([.scaleX(to: 1.006, duration: 0.7), .scaleX(to: 1, duration: 0.7)])))

        // Street lamp and its cone of light, with brighter rain inside it.
        let lamp = sprite(Tex.streetLamp(rgb(0.02, 0.02, 0.03)), at: CGPoint(x: 1520, y: 60), z: -30)
        _ = lamp
        let head = CGPoint(x: 1440, y: 682)
        glow(rgb(1, 0.78, 0.45), size: 260, at: head, alpha: 0.9, z: -29)
        let cone = sprite(Tex.cone(), at: head, anchor: CGPoint(x: 0.5, y: 1), scale: 1, z: -31,
                          color: rgb(1, 0.78, 0.45), alpha: 0.32, blend: .add)
        cone.size = CGSize(width: 620, height: 640)
        glow(rgb(1, 0.7, 0.4), size: 240, at: CGPoint(x: 1440, y: 70), alpha: 0.45, z: -48, stretch: 3)
        emitter(Emit(texture: Tex.streak(4, 60), birthRate: 70, lifetime: 0.6, lifetimeRange: 0.1,
                     position: CGPoint(x: 1440, y: 680), range: CGVector(dx: 380, dy: 0), angle: -.pi / 2 - 0.12,
                     speed: 1100, speedRange: 200, alpha: 0.55, alphaRange: 0.2, alphaSpeed: 0, scale: 0.8,
                     scaleRange: 0.3, rotation: -0.12, color: rgb(1, 0.85, 0.6), z: -28))

        // Someone walking home under a coloured umbrella.
        let walker = sprite(Tex.umbrellaFigure(rgb(0.02, 0.02, 0.03), accent: mix(a, rgb(0.85, 0.2, 0.25), 0.4)),
                            at: CGPoint(x: -120, y: 52), scale: 0.95, z: -27)
        bob(walker, dy: 4, period: 0.9)
        walker.run(.repeatForever(.sequence([.moveTo(x: W + 140, duration: 70), .moveTo(x: -140, duration: 0)])))

        // Rain: a fine far layer and heavy near streaks, splashes on the street.
        emitter(Emit(texture: Tex.streak(3, 50), birthRate: 500, lifetime: 1.2, lifetimeRange: 0.2,
                     position: CGPoint(x: W / 2 + 200, y: H + 60), range: CGVector(dx: W + 600, dy: 0),
                     angle: -.pi / 2 - 0.12, speed: 900, speedRange: 150, alpha: 0.16, alphaRange: 0.08, alphaSpeed: 0,
                     scale: 0.6, scaleRange: 0.2, rotation: -0.12, color: rgb(0.7, 0.8, 1), z: -45))
        emitter(Emit(texture: Tex.streak(5, 110), birthRate: 220, lifetime: 0.9, lifetimeRange: 0.1,
                     position: CGPoint(x: W / 2 + 200, y: H + 80), range: CGVector(dx: W + 600, dy: 0),
                     angle: -.pi / 2 - 0.12, speed: 1500, speedRange: 200, alpha: 0.22, alphaRange: 0.1, alphaSpeed: 0,
                     scale: 0.9, scaleRange: 0.3, rotation: -0.12, color: rgb(0.8, 0.85, 1), z: -5))
        emitter(Emit(texture: Tex.glow(32), birthRate: 90, lifetime: 0.35, lifetimeRange: 0.1,
                     position: CGPoint(x: W / 2, y: 40), range: CGVector(dx: W, dy: 60), angle: .pi / 2,
                     angleRange: 1.2, speed: 140, speedRange: 60, accel: CGVector(dx: 0, dy: -900), alpha: 0.5,
                     alphaSpeed: -1.2, scale: 0.18, scaleRange: 0.08, color: rgb(0.8, 0.85, 1), z: -26))

        // Mist rolling along the street.
        for i in 0..<5 {
            let m = glow(rgb(0.5, 0.55, 0.65), size: 420, at: CGPoint(x: CGFloat(i) * 480, y: 160), alpha: 0.12,
                         z: -25, stretch: 2.5)
            m.run(.repeatForever(.sequence([.moveBy(x: 240, y: 0, duration: 24), .moveBy(x: -240, y: 0, duration: 24)])))
        }

        // Drops on the lens/glass.
        for _ in 0..<34 {
            let d = sprite(Tex.drop(), at: CGPoint(x: .random(in: 0...W), y: .random(in: 0...H)),
                           anchor: CGPoint(x: 0.5, y: 0.5), scale: .random(in: 0.3...1.1), z: 5, alpha: 0.7)
            if Bool.random() {
                d.run(.repeatForever(.sequence([
                    .wait(forDuration: 2, withRange: 10),
                    .moveBy(x: .random(in: -10...10), y: -.random(in: 80...260), duration: .random(in: 1.5...4)),
                    .fadeOut(withDuration: 0.5),
                    .move(to: CGPoint(x: .random(in: 0...W), y: .random(in: 200...H)), duration: 0),
                    .fadeAlpha(to: 0.7, duration: 1.5)
                ])))
            }
        }
    }
}

// MARK: - Festival: lasers, lights and a dancing crowd

final class FestivalScene: MoodScene {
    override func build() {
        let a = accent(0), b = accent(1), c = accent(2)
        sky([mix(rgb(0.3, 0.05, 0.35), a, 0.3), mix(rgb(0.1, 0.03, 0.2), b, 0.15), rgb(0.02, 0.01, 0.05)], [0, 0.4, 1])
        let beat = 60.0 / 118.0

        let stage = glow(mix(a, rgb(1, 0.3, 0.8), 0.4), size: 700, at: CGPoint(x: W / 2, y: 220), alpha: 0.6,
                         z: -80, stretch: 3)
        stage.run(.repeatForever(.sequence([.fadeAlpha(to: 0.85, duration: beat * 0.15), .fadeAlpha(to: 0.5, duration: beat * 0.85)])))

        // Haze bokeh.
        let tints = [a, b, c, rgb(1, 0.3, 0.7), rgb(0.3, 0.8, 1)]
        for i in 0..<26 {
            let g = glow(tints[i % tints.count], size: .random(in: 80...260),
                         at: CGPoint(x: .random(in: 0...W), y: .random(in: 250...H)), alpha: .random(in: 0.06...0.2),
                         z: -78, texture: Tex.disc(64))
            twinkle(g, low: 0.02, high: g.alpha, period: 1...3)
        }

        // Lasers fanning out from two emitters on the stage, sweeping on the beat.
        for (side, origin) in [(CGFloat(-1), CGPoint(x: 560, y: 200)), (1, CGPoint(x: 1360, y: 200))] {
            glow(.white, size: 140, at: origin, alpha: 0.9, z: -60)
            for i in 0..<6 {
                let color = tints[(i + (side > 0 ? 2 : 0)) % tints.count]
                let beam = SKSpriteNode(texture: Tex.beam(), size: CGSize(width: 10, height: 1500))
                beam.anchorPoint = CGPoint(x: 0.5, y: 0)
                beam.position = origin
                beam.color = mix(color, .white, 0.2)
                beam.colorBlendFactor = 1
                beam.blendMode = .add
                beam.alpha = 0.75
                beam.zPosition = -61
                let base = side * (0.15 + CGFloat(i) * 0.14)
                beam.zRotation = base
                addChild(beam)
                let swing = SKAction.rotate(toAngle: base - side * 0.5, duration: beat * 4)
                let back = SKAction.rotate(toAngle: base + side * 0.2, duration: beat * 4)
                swing.timingMode = .easeInEaseOut
                back.timingMode = .easeInEaseOut
                beam.run(.repeatForever(.sequence([swing, back])))
                beam.run(.repeatForever(.sequence([.wait(forDuration: beat * Double(8 + i)),
                                                   .fadeAlpha(to: 0.1, duration: beat), .fadeAlpha(to: 0.75, duration: beat)])))
            }
        }

        // Spotlights from the rig above.
        for i in 0..<4 {
            let x = 300 + CGFloat(i) * 440
            let spot = sprite(Tex.cone(), at: CGPoint(x: x, y: H + 40), anchor: CGPoint(x: 0.5, y: 1), z: -70,
                              color: mix(tints[i % tints.count], .white, 0.35), alpha: 0.22, blend: .add)
            spot.size = CGSize(width: 420, height: 1100)
            sway(spot, angle: 0.35, period: beat * Double(6 + i * 2))
        }

        // The crowd, jumping on the beat.
        let back = scroller(Tex.crowd(seed: 4, height: 360, color: mix(rgb(0.12, 0.04, 0.16), a, 0.1)),
                            y: -60, period: 0, z: -40)
        let front = scroller(Tex.crowd(seed: 12, height: 300, color: .black), y: -90, period: 0, z: -30)
        for (node, delay) in [(back, beat / 2), (front, 0.0)] {
            let up = SKAction.moveBy(x: 0, y: 16, duration: beat * 0.3)
            up.timingMode = .easeOut
            let down = SKAction.moveBy(x: 0, y: -16, duration: beat * 0.7)
            down.timingMode = .easeIn
            node.run(.sequence([.wait(forDuration: delay), .repeatForever(.sequence([up, down]))]))
        }

        // Confetti in the album's colours.
        for (i, color) in [a, b, c, rgb(1, 0.85, 0.3)].enumerated() {
            emitter(Emit(texture: Tex.rect(14, 8), birthRate: 7, lifetime: 12, position: CGPoint(x: W / 2, y: H + 30),
                         range: CGVector(dx: W + 200, dy: 0), angle: -.pi / 2, angleRange: 0.5, speed: 110,
                         speedRange: 50, accel: CGVector(dx: i % 2 == 0 ? 8 : -8, dy: -10), alpha: 0.95,
                         alphaSpeed: -0.04, scale: 0.9, scaleRange: 0.4, rotationRange: .pi, spin: 3,
                         color: mix(color, .white, 0.15), blend: .alpha, z: -20))
        }

        let strobe = SKSpriteNode(color: .white, size: CGSize(width: W + 600, height: H + 400))
        strobe.position = CGPoint(x: W / 2, y: H / 2)
        strobe.zPosition = -10
        strobe.blendMode = .add
        strobe.alpha = 0
        addChild(strobe)
        strobe.run(.repeatForever(.sequence([.wait(forDuration: beat * 31),
                                             .repeat(.sequence([.fadeAlpha(to: 0.12, duration: 0.03), .fadeAlpha(to: 0, duration: beat / 4 - 0.03)]), count: 4)])))
    }
}

// MARK: - Devotion: dawn over temples and a river of diyas

final class DevotionScene: MoodScene {
    override func build() {
        let a = accent(0)
        sky([rgb(1, 0.85, 0.55), mix(rgb(1, 0.55, 0.25), a, 0.15), mix(rgb(0.6, 0.22, 0.25), a, 0.15), rgb(0.16, 0.06, 0.16)],
            [0.25, 0.45, 0.72, 1])

        let sunAt = CGPoint(x: W / 2, y: 470)
        let rays = sprite(Tex.rays(), at: sunAt, anchor: CGPoint(x: 0.5, y: 0.5), scale: 2.6, z: -92,
                          color: rgb(1, 0.85, 0.55), alpha: 0.3, blend: .add)
        rays.run(.repeatForever(.rotate(byAngle: .pi * 2, duration: 240)))
        twinkle(rays, low: 0.2, high: 0.36, period: 4...7)
        glow(rgb(1, 0.75, 0.4), size: 1400, at: sunAt, alpha: 0.6, z: -91, stretch: 1.4)
        sprite(Tex.disc(), at: sunAt, anchor: CGPoint(x: 0.5, y: 0.5), scale: 2.3, z: -90, color: rgb(1, 0.95, 0.78))

        scroller(Tex.clouds(seed: 44, height: 300), y: 620, period: 300, z: -85, alpha: 0.35, color: rgb(1, 0.7, 0.5))

        let dark = rgb(0.16, 0.06, 0.08)
        sprite(Tex.ridge(height: 300, base: 150, waves: [(2, 40), (5, 16)], seed: 9, top: rgb(0.55, 0.26, 0.24),
                         bottom: rgb(0.75, 0.42, 0.3), blur: 3), at: CGPoint(x: W / 2, y: 190), z: -70)
        sprite(Tex.temples(dark), at: CGPoint(x: W / 2, y: 178), z: -60)
        glow(rgb(1, 0.7, 0.4), size: 300, at: CGPoint(x: W / 2, y: 220), alpha: 0.3, z: -59, stretch: 7)

        // River with the sun's path shimmering on it.
        let river = SKSpriteNode(texture: Tex.texture(8, 256) { ctx in
            Tex.linear(ctx, [rgb(0.08, 0.03, 0.06), rgb(0.42, 0.18, 0.14)], from: .zero, to: CGPoint(x: 0, y: 256))
        }, size: CGSize(width: W + 600, height: 300))
        river.anchorPoint = CGPoint(x: 0.5, y: 0)
        river.position = CGPoint(x: W / 2, y: -120)
        river.zPosition = -55
        addChild(river)
        let refl = sprite(Tex.temples(dark), at: CGPoint(x: W / 2, y: 180), z: -54, alpha: 0.35)
        refl.yScale = -0.6
        for i in 0..<14 {
            let y = 170 - CGFloat(i) * 11
            let s = glow(rgb(1, 0.8, 0.5), size: 16, at: CGPoint(x: W / 2 + .random(in: -30...30), y: y), alpha: 0.6,
                         z: -53, stretch: CGFloat.random(in: 8...22) * (1 - CGFloat(i) * 0.03))
            twinkle(s, low: 0.15, high: 0.8, period: 0.3...0.9)
        }

        // Floating diyas drifting downstream.
        for i in 0..<16 {
            let depth = CGFloat.random(in: 0...1)
            let diya = SKNode()
            diya.position = CGPoint(x: CGFloat(i) / 16 * (W + 200), y: 20 + depth * 140)
            diya.zPosition = -50 + (1 - depth) * 10
            diya.setScale(1.2 - depth * 0.7)
            addChild(diya)
            let halo = SKSpriteNode(texture: Tex.glow(), size: CGSize(width: 180, height: 120))
            halo.color = rgb(1, 0.6, 0.25)
            halo.colorBlendFactor = 1
            halo.blendMode = .add
            halo.alpha = 0.55
            halo.position = CGPoint(x: 0, y: 30)
            diya.addChild(halo)
            let bowl = SKSpriteNode(texture: Tex.diya())
            bowl.anchorPoint = CGPoint(x: 0.5, y: 0)
            diya.addChild(bowl)
            let flame = SKSpriteNode(texture: Tex.flame())
            flame.anchorPoint = CGPoint(x: 0.5, y: 0)
            flame.position = CGPoint(x: 0, y: 30)
            flame.color = rgb(1, 0.75, 0.3)
            flame.colorBlendFactor = 0.7
            flame.blendMode = .add
            diya.addChild(flame)
            flame.run(.repeatForever(.sequence([.scaleY(to: 1.25, duration: .random(in: 0.12...0.25)),
                                                 .scaleY(to: 0.9, duration: .random(in: 0.12...0.25))])))
            twinkle(halo, low: 0.35, high: 0.7, period: 0.2...0.6)
            let drift = Double(60 + depth * 60)
            diya.run(.repeatForever(.sequence([.moveBy(x: -(W + 200), y: 0, duration: drift),
                                               .moveBy(x: W + 200, y: 0, duration: 0)])))
            bob(diya, dy: 4, period: .random(in: 2...3.5))
        }

        // Marigold petals and dust in the light.
        emitter(Emit(texture: Tex.petal(), birthRate: 4, lifetime: 18, position: CGPoint(x: W / 2, y: H + 30),
                     range: CGVector(dx: W + 200, dy: 0), angle: -.pi / 2, angleRange: 0.5, speed: 60, speedRange: 25,
                     accel: CGVector(dx: -5, dy: -3), alpha: 0.95, alphaSpeed: -0.03, scale: 0.42, scaleRange: 0.2,
                     rotationRange: .pi, spin: 1.2, color: rgb(1, 0.62, 0.1), blend: .alpha, z: -20))
        emitter(Emit(texture: Tex.glow(32), birthRate: 8, lifetime: 12, position: CGPoint(x: W / 2, y: 600),
                     range: CGVector(dx: 1000, dy: 600), angleRange: .pi * 2, speed: 8, speedRange: 6, alpha: 0.6,
                     scale: 0.2, scaleRange: 0.12, color: rgb(1, 0.9, 0.65), z: -80, fadeIn: true))

        every(8...16) { [weak self] in self?.flyBirds() }
    }

    private func flyBirds() {
        let fromLeft = Bool.random()
        let birds = sprite(Tex.birds(), at: CGPoint(x: fromLeft ? -150 : W + 150, y: .random(in: 640...900)),
                           anchor: CGPoint(x: 0.5, y: 0.5), scale: .random(in: 0.4...0.8), z: -75,
                           color: rgb(0.2, 0.08, 0.08), alpha: 0.85)
        if fromLeft { birds.xScale *= -1 }
        birds.run(.sequence([.group([.moveBy(x: (fromLeft ? 1 : -1) * (W + 400), y: .random(in: -40...120), duration: 30),
                                     .repeat(.sequence([.scaleY(to: birds.yScale * 0.6, duration: 0.35),
                                                        .scaleY(to: birds.yScale, duration: 0.35)]), count: 44)]),
                             .removeFromParent()]))
    }
}

// MARK: - Starry night: aurora, the milky way and a campfire

final class StarryNightScene: MoodScene {
    override func build() {
        let a = accent(0), b = accent(1)
        sky([mix(rgb(0.08, 0.16, 0.26), a, 0.2), mix(rgb(0.04, 0.06, 0.16), b, 0.12), rgb(0.01, 0.01, 0.04)], [0, 0.45, 1])

        let milky = sprite(Tex.milkyWay(seed: 3), at: CGPoint(x: W / 2, y: 720), anchor: CGPoint(x: 0.5, y: 0.5),
                           scale: 1.25, z: -95, color: mix(rgb(0.8, 0.8, 1), b, 0.25), alpha: 0.55, blend: .add)
        milky.zRotation = -0.32
        milky.run(.repeatForever(.rotate(byAngle: 0.08, duration: 200)))

        for _ in 0..<260 {
            let s = sprite(Tex.disc(16), at: CGPoint(x: .random(in: -200...(W + 200)), y: .random(in: 280...(H + 200))),
                           anchor: CGPoint(x: 0.5, y: 0.5), scale: .random(in: 0.12...0.45), z: -94,
                           color: mix(.white, [rgb(0.7, 0.8, 1), rgb(1, 0.9, 0.7)].randomElement()!, 0.5))
            twinkle(s, low: 0.15, high: .random(in: 0.6...1), period: 0.8...4)
        }

        // Aurora curtains in the album's colours.
        let curtainTints = [mix(rgb(0.3, 1, 0.7), a, 0.45), mix(rgb(0.5, 0.4, 1), b, 0.45), mix(rgb(0.2, 0.8, 1), a, 0.3)]
        for (i, tint) in curtainTints.enumerated() {
            let curtain = sprite(Tex.aurora(seed: UInt64(10 + i)), at: CGPoint(x: W / 2 + CGFloat(i - 1) * 140, y: 430),
                                 anchor: CGPoint(x: 0.5, y: 0), scale: 1.15, z: -90 + CGFloat(i),
                                 color: tint, alpha: 0.32, blend: .add)
            let up = SKAction.scaleY(to: 1.35, duration: .random(in: 7...11))
            let down = SKAction.scaleY(to: 1.0, duration: .random(in: 7...11))
            up.timingMode = .easeInEaseOut
            down.timingMode = .easeInEaseOut
            curtain.run(.repeatForever(.sequence([up, down])))
            curtain.run(.repeatForever(.sequence([.moveBy(x: 160, y: 0, duration: .random(in: 16...24)),
                                                   .moveBy(x: -160, y: 0, duration: .random(in: 16...24))])))
            twinkle(curtain, low: 0.18, high: 0.42, period: 3...6)
        }

        glow(rgb(0.85, 0.9, 1), size: 600, at: CGPoint(x: 1560, y: 880), alpha: 0.35, z: -89)
        sprite(Tex.disc(), at: CGPoint(x: 1560, y: 880), anchor: CGPoint(x: 0.5, y: 0.5), scale: 1.15, z: -88,
               color: rgb(0.96, 0.96, 1))

        let far = mix(rgb(0.12, 0.16, 0.28), a, 0.1)
        sprite(Tex.ridge(height: 520, base: 300, waves: [(2, 120), (5, 50), (13, 14)], seed: 14, top: far,
                         bottom: mix(far, rgb(0.2, 0.3, 0.4), 0.4), blur: 2.5), at: CGPoint(x: W / 2, y: 60), z: -60)
        glow(rgb(0.4, 0.6, 0.8), size: 300, at: CGPoint(x: W / 2, y: 300), alpha: 0.2, z: -58, stretch: 7)
        let near = rgb(0.02, 0.03, 0.06)
        sprite(Tex.ridge(height: 300, base: 150, waves: [(1, 30), (4, 18), (11, 6)], seed: 15, top: near, bottom: .black,
                         trees: 64), at: CGPoint(x: W / 2, y: 0), z: -40)

        // Tent and campfire.
        let fire = rgb(1, 0.55, 0.2)
        sprite(Tex.tent(near, glow: rgb(1, 0.65, 0.3)), at: CGPoint(x: 1290, y: 148), scale: 0.8, z: -39)
        let halo = glow(fire, size: 420, at: CGPoint(x: 1430, y: 170), alpha: 0.5, z: -38)
        twinkle(halo, low: 0.35, high: 0.6, period: 0.15...0.4)
        let flame = sprite(Tex.flame(), at: CGPoint(x: 1430, y: 150), scale: 1.4, z: -37, color: fire, blend: .add)
        flame.run(.repeatForever(.sequence([.scaleY(to: 1.8, duration: 0.18), .scaleY(to: 1.3, duration: 0.22)])))
        emitter(Emit(texture: Tex.glow(32), birthRate: 10, lifetime: 3, position: CGPoint(x: 1430, y: 180),
                     range: CGVector(dx: 30, dy: 0), angle: .pi / 2, angleRange: 0.4, speed: 70, speedRange: 30,
                     accel: CGVector(dx: 6, dy: 10), alpha: 0.9, alphaSpeed: -0.3, scale: 0.12, scaleRange: 0.06,
                     color: rgb(1, 0.6, 0.25), z: -36))

        emitter(Emit(texture: Tex.glow(64), birthRate: 4, lifetime: 8, position: CGPoint(x: W / 2, y: 160),
                     range: CGVector(dx: W, dy: 200), angleRange: .pi * 2, speed: 14, speedRange: 10, alpha: 0.9,
                     scale: 0.13, scaleRange: 0.06, color: mix(rgb(0.7, 1, 0.5), a, 0.2), z: -30, fadeIn: true))

        every(3.5...8) { [weak self] in self?.shootingStar() }
    }

    private func shootingStar() {
        let start = CGPoint(x: .random(in: 200...(W - 100)), y: .random(in: 750...1060))
        let angle = CGFloat.random(in: (.pi + 0.3)...(.pi + 0.7))
        let star = SKSpriteNode(texture: Tex.streak(4, 220))
        star.anchorPoint = CGPoint(x: 0.5, y: 1)
        star.position = start
        star.zRotation = angle - .pi / 2 + .pi
        star.blendMode = .add
        star.zPosition = -92
        star.alpha = 0
        addChild(star)
        let distance: CGFloat = .random(in: 350...650)
        star.run(.sequence([.group([.sequence([.fadeAlpha(to: 0.95, duration: 0.1), .wait(forDuration: 0.4), .fadeOut(withDuration: 0.4)]),
                                    .moveBy(x: cos(angle) * distance, y: sin(angle) * distance, duration: 0.9)]),
                            .removeFromParent()]))
    }
}

// MARK: - SwiftUI host

struct MoodSceneView: View {
    let mood: Mood
    let palette: ArtworkPalette
    let isPlaying: Bool

    @State private var scene: MoodScene?

    var body: some View {
        ZStack {
            Color.black
            if let scene {
                SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder, .shouldCullNonVisibleNodes])
                    .transition(.opacity)
            }
        }
        .onAppear {
            let made = MoodScene.make(mood, accents: palette.colors.map { NSColor($0) })
            made.playing = isPlaying
            withAnimation(.easeInOut(duration: 1.2)) { scene = made }
        }
        .onChange(of: isPlaying) { _, playing in scene?.playing = playing }
    }
}

/// Film grain and a soft vignette on top of everything, so it reads as filmed, not drawn.
struct FilmFinish: View {
    var grain: Double = 0.07
    var vignette: Double = 0.65
    private static let noise = Tex.grain()

    var body: some View {
        ZStack {
            RadialGradient(colors: [.clear, .black.opacity(vignette)], center: .center, startRadius: 200, endRadius: 1100)
            Color.clear
                .overlay(alignment: .topLeading) {
                    TimelineView(.animation(minimumInterval: 1.0 / 24)) { context in
                        let k = Int(context.date.timeIntervalSinceReferenceDate * 24)
                        Image(decorative: Self.noise, scale: 1)
                            .resizable(resizingMode: .tile)
                            .frame(width: 3200, height: 2200)
                            .offset(x: -CGFloat((k * 73) % 256), y: -CGFloat((k * 151) % 256))
                            .blendMode(.overlay)
                            .opacity(grain)
                    }
                }
                .clipped()
        }
        .allowsHitTesting(false)
    }
}

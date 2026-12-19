import AppKit
import CoreImage
import SpriteKit

struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func mix(_ a: NSColor, _ b: NSColor, _ t: CGFloat) -> NSColor {
    let x = a.usingColorSpace(.sRGB) ?? a, y = b.usingColorSpace(.sRGB) ?? b
    return NSColor(srgbRed: x.redComponent + (y.redComponent - x.redComponent) * t,
                   green: x.greenComponent + (y.greenComponent - x.greenComponent) * t,
                   blue: x.blueComponent + (y.blueComponent - x.blueComponent) * t,
                   alpha: x.alphaComponent + (y.alphaComponent - x.alphaComponent) * t)
}

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

extension NSColor {
    func a(_ alpha: CGFloat) -> NSColor { withAlphaComponent(alpha) }
}

/// Procedural textures drawn with CoreGraphics (y-up, like SpriteKit).
enum Tex {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static let ciContext = CIContext()
    nonisolated(unsafe) private static var cache: [String: SKTexture] = [:]

    // MARK: Basics

    static func image(_ w: CGFloat, _ h: CGFloat, _ draw: (CGContext) -> Void) -> CGImage {
        let ctx = CGContext(data: nil, width: max(1, Int(w)), height: max(1, Int(h)), bitsPerComponent: 8,
                            bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        draw(ctx)
        return ctx.makeImage()!
    }

    static func texture(_ w: CGFloat, _ h: CGFloat, blur: Double = 0, _ draw: (CGContext) -> Void) -> SKTexture {
        var img = image(w, h, draw)
        if blur > 0 { img = blurred(img, blur) }
        let texture = SKTexture(cgImage: img)
        texture.filteringMode = .linear
        return texture
    }

    static func cached(_ key: String, _ make: () -> SKTexture) -> SKTexture {
        if let t = cache[key] { return t }
        let t = make()
        cache[key] = t
        return t
    }

    static func blurred(_ img: CGImage, _ sigma: Double) -> CGImage {
        let input = CIImage(cgImage: img)
        let output = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
        return ciContext.createCGImage(output, from: input.extent) ?? img
    }

    static func gradient(_ colors: [NSColor], _ locations: [CGFloat]?) -> CGGradient {
        let cg = colors.map { ($0.usingColorSpace(.sRGB) ?? $0).cgColor } as CFArray
        if let locations { return CGGradient(colorsSpace: space, colors: cg, locations: locations)! }
        return CGGradient(colorsSpace: space, colors: cg, locations: nil)!
    }

    static func linear(_ ctx: CGContext, _ colors: [NSColor], _ locations: [CGFloat]? = nil, from: CGPoint, to: CGPoint) {
        ctx.drawLinearGradient(gradient(colors, locations), start: from, end: to,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    static func radial(_ ctx: CGContext, _ colors: [NSColor], _ locations: [CGFloat]? = nil, center: CGPoint, radius: CGFloat) {
        ctx.drawRadialGradient(gradient(colors, locations), startCenter: center, startRadius: 0,
                               endCenter: center, endRadius: radius, options: [])
    }

    static func fill(_ ctx: CGContext, _ path: CGPath, _ color: NSColor) {
        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    // MARK: Light

    /// Soft white light; tint with a sprite's colour.
    static func glow(_ d: CGFloat = 256) -> SKTexture {
        cached("glow\(d)") {
            texture(d, d) { ctx in
                radial(ctx, [.white, .white.a(0.4), .white.a(0.1), .white.a(0)], [0, 0.25, 0.6, 1],
                       center: CGPoint(x: d / 2, y: d / 2), radius: d / 2)
            }
        }
    }

    /// A solid disc with a soft edge (sun, moon, lamp bulbs).
    static func disc(_ d: CGFloat = 128) -> SKTexture {
        cached("disc\(d)") {
            texture(d, d) { ctx in
                radial(ctx, [.white, .white, .white.a(0)], [0, 0.8, 1], center: CGPoint(x: d / 2, y: d / 2), radius: d / 2)
            }
        }
    }

    /// A light cone: narrow at the top, wide at the bottom.
    static func cone(_ w: CGFloat = 400, _ h: CGFloat = 800) -> SKTexture {
        cached("cone\(w)x\(h)") {
            texture(w, h, blur: 10) { ctx in
                let p = CGMutablePath()
                p.move(to: CGPoint(x: w / 2 - 6, y: h))
                p.addLine(to: CGPoint(x: w / 2 + 6, y: h))
                p.addLine(to: CGPoint(x: w, y: 0))
                p.addLine(to: CGPoint(x: 0, y: 0))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.clip()
                linear(ctx, [.white.a(0), .white.a(0.35), .white.a(0.9)], [0, 0.6, 1], from: .zero, to: CGPoint(x: 0, y: h))
            }
        }
    }

    /// A vertical beam, bright at the bottom.
    static func beam() -> SKTexture {
        cached("beam") {
            texture(24, 512) { ctx in
                ctx.saveGState()
                linear(ctx, [.white, .white.a(0.5), .white.a(0)], [0, 0.4, 1], from: .zero, to: CGPoint(x: 0, y: 512))
                ctx.restoreGState()
            }
        }
    }

    static func streak(_ w: CGFloat = 6, _ h: CGFloat = 90) -> SKTexture {
        cached("streak\(w)x\(h)") {
            texture(w, h) { ctx in
                let p = CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2, transform: nil)
                ctx.addPath(p)
                ctx.clip()
                linear(ctx, [.white.a(0), .white.a(0.9)], from: .zero, to: CGPoint(x: 0, y: h))
            }
        }
    }

    // MARK: Shapes

    static func heart() -> SKTexture {
        cached("heart") {
            texture(64, 60) { ctx in
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 32, y: 4))
                p.addCurve(to: CGPoint(x: 2, y: 40), control1: CGPoint(x: 20, y: 16), control2: CGPoint(x: 2, y: 26))
                p.addCurve(to: CGPoint(x: 32, y: 46), control1: CGPoint(x: 2, y: 60), control2: CGPoint(x: 26, y: 62))
                p.addCurve(to: CGPoint(x: 62, y: 40), control1: CGPoint(x: 38, y: 62), control2: CGPoint(x: 62, y: 60))
                p.addCurve(to: CGPoint(x: 32, y: 4), control1: CGPoint(x: 62, y: 26), control2: CGPoint(x: 44, y: 16))
                ctx.addPath(p)
                ctx.clip()
                radial(ctx, [.white, .white.a(0.75)], center: CGPoint(x: 24, y: 44), radius: 50)
            }
        }
    }

    static func petal() -> SKTexture {
        cached("petal") {
            texture(40, 24) { ctx in
                ctx.addEllipse(in: CGRect(x: 2, y: 2, width: 36, height: 20))
                ctx.clip()
                linear(ctx, [.white, .white.a(0.6)], from: CGPoint(x: 0, y: 0), to: CGPoint(x: 40, y: 24))
            }
        }
    }

    static func rect(_ w: CGFloat, _ h: CGFloat) -> SKTexture {
        cached("rect\(w)x\(h)") {
            texture(w, h) { ctx in
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
    }

    /// A raindrop sitting on glass: dark body, bright rim highlight.
    static func drop() -> SKTexture {
        cached("drop") {
            texture(48, 48) { ctx in
                radial(ctx, [.white.a(0.05), .white.a(0.12), .white.a(0.5), .white.a(0)], [0, 0.6, 0.85, 1],
                       center: CGPoint(x: 24, y: 24), radius: 24)
                ctx.setFillColor(NSColor.white.a(0.8).cgColor)
                ctx.fillEllipse(in: CGRect(x: 14, y: 28, width: 7, height: 5))
            }
        }
    }

    static func clouds(seed: UInt64, width: CGFloat = 1920, height: CGFloat = 360) -> SKTexture {
        var rng = SeededRNG(state: seed)
        return texture(width, height, blur: 8) { ctx in
            for _ in 0..<16 {
                let cx = CGFloat.random(in: 80...(width - 80), using: &rng)
                let cy = CGFloat.random(in: height * 0.3...height * 0.75, using: &rng)
                for _ in 0..<6 {
                    let r = CGFloat.random(in: 40...110, using: &rng)
                    let c = CGPoint(x: cx + .random(in: -120...120, using: &rng), y: cy + .random(in: -25...25, using: &rng))
                    radial(ctx, [.white.a(0.55), .white.a(0)], center: c, radius: r)
                }
            }
        }
    }

    /// A tileable silhouette ridge (mountains/hills), optionally crowned with pine trees.
    static func ridge(width W: CGFloat = 1920, height H: CGFloat, base: CGFloat, waves: [(Int, CGFloat)],
                      seed: UInt64, top: NSColor, bottom: NSColor, trees: CGFloat = 0, blur: Double = 0) -> SKTexture {
        var rng = SeededRNG(state: seed)
        let phases = waves.map { _ in CGFloat.random(in: 0...(2 * .pi), using: &rng) }
        func y(_ x: CGFloat) -> CGFloat {
            var v = base
            for (i, wave) in waves.enumerated() {
                v += wave.1 * sin(2 * .pi * CGFloat(wave.0) * x / W + phases[i])
            }
            return v
        }
        let peak = base + waves.reduce(0) { $0 + $1.1 }
        return texture(W, H, blur: blur) { ctx in
            let p = CGMutablePath()
            p.move(to: .zero)
            var x: CGFloat = 0
            while x <= W { p.addLine(to: CGPoint(x: x, y: y(x))); x += 4 }
            p.addLine(to: CGPoint(x: W, y: 0))
            p.closeSubpath()
            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()
            linear(ctx, [bottom, top], from: .zero, to: CGPoint(x: 0, y: peak))
            ctx.restoreGState()

            guard trees > 0 else { return }
            let t = CGMutablePath()
            var tx: CGFloat = 6
            while tx < W - 6 {
                let h = CGFloat.random(in: trees * 0.45...trees, using: &rng)
                let w = h * 0.36
                let by = y(tx) - 6
                for tier in 0..<3 {
                    let ty = by + h * CGFloat(tier) * 0.25
                    let tw = w * (1 - CGFloat(tier) * 0.22)
                    t.move(to: CGPoint(x: tx - tw / 2, y: ty))
                    t.addLine(to: CGPoint(x: tx, y: ty + h * (0.6 - CGFloat(tier) * 0.08)))
                    t.addLine(to: CGPoint(x: tx + tw / 2, y: ty))
                    t.closeSubpath()
                }
                tx += CGFloat.random(in: 7...30, using: &rng)
            }
            fill(ctx, t, mix(top, bottom, 0.15))
        }
    }

    // MARK: Road trip

    static func car(body: NSColor, rim: NSColor, window: NSColor) -> SKTexture {
        texture(420, 150) { ctx in
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 14, y: 30))
            p.addLine(to: CGPoint(x: 14, y: 62))
            p.addQuadCurve(to: CGPoint(x: 42, y: 80), control: CGPoint(x: 16, y: 78))
            p.addLine(to: CGPoint(x: 118, y: 86))
            p.addQuadCurve(to: CGPoint(x: 170, y: 128), control: CGPoint(x: 140, y: 122))
            p.addLine(to: CGPoint(x: 262, y: 130))
            p.addQuadCurve(to: CGPoint(x: 320, y: 88), control: CGPoint(x: 298, y: 124))
            p.addLine(to: CGPoint(x: 388, y: 78))
            p.addQuadCurve(to: CGPoint(x: 408, y: 54), control: CGPoint(x: 408, y: 72))
            p.addLine(to: CGPoint(x: 408, y: 32))
            p.addQuadCurve(to: CGPoint(x: 394, y: 20), control: CGPoint(x: 408, y: 20))
            p.addLine(to: CGPoint(x: 28, y: 20))
            p.addQuadCurve(to: CGPoint(x: 14, y: 30), control: CGPoint(x: 14, y: 20))
            p.closeSubpath()
            fill(ctx, p, body)

            // Rim light along the roofline.
            ctx.saveGState()
            ctx.addPath(p)
            ctx.clip()
            linear(ctx, [rim.a(0), rim.a(0), rim.a(0.55)], [0, 0.75, 1], from: CGPoint(x: 0, y: 20), to: CGPoint(x: 0, y: 132))
            ctx.restoreGState()

            let w1 = CGMutablePath()
            w1.move(to: CGPoint(x: 134, y: 88))
            w1.addQuadCurve(to: CGPoint(x: 174, y: 121), control: CGPoint(x: 148, y: 115))
            w1.addLine(to: CGPoint(x: 212, y: 122))
            w1.addLine(to: CGPoint(x: 213, y: 89))
            w1.closeSubpath()
            let w2 = CGMutablePath()
            w2.move(to: CGPoint(x: 222, y: 89))
            w2.addLine(to: CGPoint(x: 222, y: 122))
            w2.addLine(to: CGPoint(x: 258, y: 122))
            w2.addQuadCurve(to: CGPoint(x: 302, y: 90), control: CGPoint(x: 290, y: 118))
            w2.closeSubpath()
            for w in [w1, w2] {
                ctx.saveGState()
                ctx.addPath(w)
                ctx.clip()
                linear(ctx, [window, window.a(0.35)], from: CGPoint(x: 0, y: 88), to: CGPoint(x: 0, y: 122))
                ctx.restoreGState()
            }
            // Wheel arches and a door seam.
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillEllipse(in: CGRect(x: 56, y: -22, width: 84, height: 84))
            ctx.fillEllipse(in: CGRect(x: 278, y: -22, width: 84, height: 84))
            ctx.setStrokeColor(NSColor.white.a(0.08).cgColor)
            ctx.setLineWidth(1.5)
            ctx.move(to: CGPoint(x: 217, y: 84)); ctx.addLine(to: CGPoint(x: 217, y: 30)); ctx.strokePath()
        }
    }

    static func wheel() -> SKTexture {
        cached("wheel") {
            texture(80, 80) { ctx in
                ctx.setFillColor(rgb(0.06, 0.06, 0.07).cgColor)
                ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: 80, height: 80))
                ctx.setFillColor(rgb(0.42, 0.42, 0.46).cgColor)
                ctx.fillEllipse(in: CGRect(x: 20, y: 20, width: 40, height: 40))
                ctx.setStrokeColor(rgb(0.12, 0.12, 0.14).cgColor)
                ctx.setLineWidth(4)
                for i in 0..<5 {
                    let a = CGFloat(i) * 2 * .pi / 5
                    ctx.move(to: CGPoint(x: 40, y: 40))
                    ctx.addLine(to: CGPoint(x: 40 + cos(a) * 19, y: 40 + sin(a) * 19))
                }
                ctx.strokePath()
                ctx.setFillColor(rgb(0.7, 0.7, 0.74).cgColor)
                ctx.fillEllipse(in: CGRect(x: 35, y: 35, width: 10, height: 10))
            }
        }
    }

    static func headlightBeam() -> SKTexture {
        cached("headlight") {
            texture(600, 240, blur: 8) { ctx in
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: 112))
                p.addLine(to: CGPoint(x: 0, y: 128))
                p.addLine(to: CGPoint(x: 600, y: 200))
                p.addLine(to: CGPoint(x: 600, y: 10))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.clip()
                linear(ctx, [.white.a(0.75), .white.a(0)], from: .zero, to: CGPoint(x: 600, y: 0))
            }
        }
    }

    static func poles(height H: CGFloat = 420) -> SKTexture {
        texture(1920, H, blur: 2.5) { ctx in
            let xs: [CGFloat] = [260, 900, 1540]
            ctx.setFillColor(rgb(0.02, 0.02, 0.03).cgColor)
            for x in xs {
                ctx.fill(CGRect(x: x - 6, y: 0, width: 12, height: H - 20))
                ctx.fill(CGRect(x: x - 46, y: H - 44, width: 92, height: 7))
            }
            ctx.setStrokeColor(rgb(0.02, 0.02, 0.03).cgColor)
            ctx.setLineWidth(2)
            for (a, b) in [(-380.0, 260.0), (260, 900), (900, 1540), (1540, 2180)] as [(CGFloat, CGFloat)] {
                for dy: CGFloat in [-40, -28] {
                    ctx.move(to: CGPoint(x: a, y: H + dy))
                    ctx.addQuadCurve(to: CGPoint(x: b, y: H + dy), control: CGPoint(x: (a + b) / 2, y: H + dy - 70))
                }
            }
            ctx.strokePath()
        }
    }

    static func dashes() -> SKTexture {
        cached("dashes") {
            texture(1920, 10) { ctx in
                ctx.setFillColor(NSColor.white.a(0.75).cgColor)
                var x: CGFloat = 0
                while x < 1920 { ctx.fill(CGRect(x: x, y: 0, width: 90, height: 10)); x += 192 }
            }
        }
    }

    // MARK: Romance

    static func tree(dark: NSColor) -> SKTexture {
        texture(520, 520) { ctx in
            let trunk = CGMutablePath()
            trunk.move(to: CGPoint(x: 240, y: 0))
            trunk.addQuadCurve(to: CGPoint(x: 236, y: 260), control: CGPoint(x: 226, y: 140))
            trunk.addLine(to: CGPoint(x: 268, y: 260))
            trunk.addQuadCurve(to: CGPoint(x: 278, y: 0), control: CGPoint(x: 262, y: 140))
            trunk.closeSubpath()
            fill(ctx, trunk, dark)
            var rng = SeededRNG(state: 7)
            ctx.setFillColor(dark.cgColor)
            for _ in 0..<26 {
                let r = CGFloat.random(in: 50...95, using: &rng)
                let c = CGPoint(x: 255 + .random(in: -170...170, using: &rng), y: 340 + .random(in: -70...90, using: &rng))
                ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.8, width: r * 2, height: r * 1.6))
            }
        }
    }

    /// Two tiny figures on a bench, one leaning on the other.
    static func couple(dark: NSColor, accent: NSColor) -> SKTexture {
        texture(260, 180) { ctx in
            ctx.setFillColor(dark.cgColor)
            // Bench
            ctx.fill(CGRect(x: 30, y: 52, width: 200, height: 8))
            ctx.fill(CGRect(x: 30, y: 84, width: 200, height: 6))
            ctx.fill(CGRect(x: 40, y: 0, width: 6, height: 54))
            ctx.fill(CGRect(x: 214, y: 0, width: 6, height: 54))
            // Left figure (him)
            ctx.fillEllipse(in: CGRect(x: 92, y: 128, width: 32, height: 34))
            let him = CGPath(roundedRect: CGRect(x: 88, y: 58, width: 40, height: 70), cornerWidth: 16, cornerHeight: 16, transform: nil)
            fill(ctx, him, dark)
            ctx.fill(CGRect(x: 96, y: 54, width: 50, height: 14))
            ctx.fill(CGRect(x: 136, y: 2, width: 12, height: 62))
            // Right figure (her), head on his shoulder
            ctx.setFillColor(dark.cgColor)
            ctx.fillEllipse(in: CGRect(x: 124, y: 120, width: 30, height: 32))
            let hair = CGMutablePath()
            hair.addEllipse(in: CGRect(x: 138, y: 96, width: 22, height: 44))
            fill(ctx, hair, dark)
            let her = CGPath(roundedRect: CGRect(x: 136, y: 58, width: 36, height: 64), cornerWidth: 16, cornerHeight: 16, transform: nil)
            fill(ctx, her, dark)
            ctx.fill(CGRect(x: 150, y: 54, width: 46, height: 12))
            ctx.fill(CGRect(x: 184, y: 2, width: 11, height: 60))
            // A scarf catching the light.
            let scarf = CGMutablePath()
            scarf.move(to: CGPoint(x: 140, y: 118))
            scarf.addQuadCurve(to: CGPoint(x: 176, y: 108), control: CGPoint(x: 160, y: 124))
            scarf.addQuadCurve(to: CGPoint(x: 196, y: 84), control: CGPoint(x: 190, y: 104))
            scarf.addLine(to: CGPoint(x: 190, y: 80))
            scarf.addQuadCurve(to: CGPoint(x: 140, y: 110), control: CGPoint(x: 168, y: 100))
            scarf.closeSubpath()
            fill(ctx, scarf, accent)
        }
    }

    // MARK: Monsoon

    static func skyline(seed: UInt64, building: NSColor, warm: NSColor, cool: NSColor) -> SKTexture {
        var rng = SeededRNG(state: seed)
        return texture(1920, 560, blur: 3) { ctx in
            var x: CGFloat = -20
            while x < 1940 {
                let w = CGFloat.random(in: 70...170, using: &rng)
                let h = CGFloat.random(in: 160...520, using: &rng)
                ctx.setFillColor(building.cgColor)
                ctx.fill(CGRect(x: x, y: 0, width: w, height: h))
                var wy: CGFloat = 20
                while wy < h - 16 {
                    var wx = x + 8
                    while wx < x + w - 12 {
                        if CGFloat.random(in: 0...1, using: &rng) < 0.3 {
                            let lit = CGFloat.random(in: 0...1, using: &rng) < 0.7 ? warm : cool
                            ctx.setFillColor(lit.a(.random(in: 0.35...0.9, using: &rng)).cgColor)
                            ctx.fill(CGRect(x: wx, y: wy, width: 7, height: 9))
                        }
                        wx += 14
                    }
                    wy += 18
                }
                x += w + .random(in: 2...14, using: &rng)
            }
        }
    }

    static func streetLamp(_ dark: NSColor) -> SKTexture {
        texture(200, 700) { ctx in
            ctx.setFillColor(dark.cgColor)
            ctx.fill(CGRect(x: 92, y: 0, width: 14, height: 640))
            ctx.fill(CGRect(x: 80, y: 0, width: 38, height: 30))
            let arm = CGMutablePath()
            arm.move(to: CGPoint(x: 99, y: 640))
            arm.addQuadCurve(to: CGPoint(x: 20, y: 640), control: CGPoint(x: 70, y: 700))
            ctx.addPath(arm)
            ctx.setStrokeColor(dark.cgColor)
            ctx.setLineWidth(8)
            ctx.strokePath()
            let head = CGMutablePath()
            head.move(to: CGPoint(x: -4, y: 640))
            head.addLine(to: CGPoint(x: 44, y: 640))
            head.addLine(to: CGPoint(x: 34, y: 620))
            head.addLine(to: CGPoint(x: 6, y: 620))
            head.closeSubpath()
            fill(ctx, head, dark)
        }
    }

    static func umbrellaFigure(_ dark: NSColor, accent: NSColor) -> SKTexture {
        texture(170, 270) { ctx in
            let canopy = CGMutablePath()
            canopy.move(to: CGPoint(x: 8, y: 196))
            canopy.addQuadCurve(to: CGPoint(x: 162, y: 196), control: CGPoint(x: 85, y: 300))
            for i in stride(from: 4, through: 0, by: -1) {
                let x0 = 8 + CGFloat(i + 1) * 30.8, x1 = 8 + CGFloat(i) * 30.8
                canopy.addQuadCurve(to: CGPoint(x: x1, y: 196), control: CGPoint(x: (x0 + x1) / 2, y: 206))
            }
            canopy.closeSubpath()
            fill(ctx, canopy, accent)
            ctx.setStrokeColor(dark.cgColor)
            ctx.setLineWidth(4)
            ctx.move(to: CGPoint(x: 85, y: 250)); ctx.addLine(to: CGPoint(x: 85, y: 140)); ctx.strokePath()
            ctx.setFillColor(dark.cgColor)
            ctx.fillEllipse(in: CGRect(x: 70, y: 160, width: 28, height: 30))
            let coat = CGMutablePath()
            coat.move(to: CGPoint(x: 62, y: 60))
            coat.addLine(to: CGPoint(x: 70, y: 160))
            coat.addLine(to: CGPoint(x: 100, y: 160))
            coat.addLine(to: CGPoint(x: 110, y: 60))
            coat.closeSubpath()
            fill(ctx, coat, dark)
            ctx.fill(CGRect(x: 72, y: 0, width: 9, height: 62))
            ctx.fill(CGRect(x: 91, y: 0, width: 9, height: 62))
        }
    }

    // MARK: Festival

    static func crowd(seed: UInt64, height H: CGFloat, color: NSColor) -> SKTexture {
        var rng = SeededRNG(state: seed)
        return texture(1920, H) { ctx in
            ctx.setFillColor(color.cgColor)
            var x: CGFloat = -30
            while x < 1950 {
                let r = CGFloat.random(in: 15...23, using: &rng)
                let headY = H * 0.55 + .random(in: -25...30, using: &rng)
                ctx.fillEllipse(in: CGRect(x: x - r, y: headY - r, width: r * 2, height: r * 2.1))
                ctx.fillEllipse(in: CGRect(x: x - r * 2.6, y: headY - r * 3.6, width: r * 5.2, height: r * 3))
                ctx.fill(CGRect(x: x - r * 2.6, y: 0, width: r * 5.2, height: headY - r * 2.2))
                if CGFloat.random(in: 0...1, using: &rng) < 0.3 {
                    let side: CGFloat = CGFloat.random(in: 0...1, using: &rng) < 0.5 ? -1 : 1
                    let arm = CGMutablePath()
                    let sx = x + side * r * 1.6, sy = headY - r * 1.4
                    let hx = sx + side * .random(in: 10...40, using: &rng), hy = headY + .random(in: 60...110, using: &rng)
                    arm.move(to: CGPoint(x: sx, y: sy))
                    arm.addLine(to: CGPoint(x: hx, y: hy))
                    ctx.addPath(arm)
                    ctx.setStrokeColor(color.cgColor)
                    ctx.setLineWidth(r * 0.65)
                    ctx.setLineCap(.round)
                    ctx.strokePath()
                    ctx.fillEllipse(in: CGRect(x: hx - r * 0.5, y: hy - r * 0.3, width: r, height: r * 1.2))
                }
                x += .random(in: 26...48, using: &rng)
            }
        }
    }

    // MARK: Devotion

    static func temples(_ dark: NSColor) -> SKTexture {
        texture(1920, 420) { ctx in
            ctx.setFillColor(dark.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 1920, height: 40))
            // Ghat steps
            for i in 0..<5 {
                ctx.fill(CGRect(x: 380 - CGFloat(i) * 40, y: 30 + CGFloat(i) * 10, width: 1160 + CGFloat(i) * 80, height: 10))
            }
            func shikhara(_ x: CGFloat, _ base: CGFloat, _ h: CGFloat, _ w: CGFloat) {
                ctx.fill(CGRect(x: x - w * 0.7, y: base - 20, width: w * 1.4, height: 24))
                ctx.fill(CGRect(x: x - w * 0.55, y: base, width: w * 1.1, height: h * 0.18))
                let p = CGMutablePath()
                p.move(to: CGPoint(x: x - w / 2, y: base + h * 0.16))
                p.addQuadCurve(to: CGPoint(x: x, y: base + h), control: CGPoint(x: x - w * 0.5, y: base + h * 0.8))
                p.addQuadCurve(to: CGPoint(x: x + w / 2, y: base + h * 0.16), control: CGPoint(x: x + w * 0.5, y: base + h * 0.8))
                p.closeSubpath()
                fill(ctx, p, dark)
                ctx.fillEllipse(in: CGRect(x: x - w * 0.12, y: base + h - 6, width: w * 0.24, height: w * 0.14))
                ctx.fill(CGRect(x: x - 1.5, y: base + h, width: 3, height: h * 0.14))
                let flag = CGMutablePath()
                flag.move(to: CGPoint(x: x + 1.5, y: base + h * 1.14))
                flag.addLine(to: CGPoint(x: x + w * 0.3, y: base + h * 1.1))
                flag.addLine(to: CGPoint(x: x + 1.5, y: base + h * 1.05))
                fill(ctx, flag, dark)
            }
            func dome(_ x: CGFloat, _ base: CGFloat, _ r: CGFloat) {
                ctx.fill(CGRect(x: x - r * 1.1, y: base - 10, width: r * 2.2, height: r * 0.9))
                ctx.addArc(center: CGPoint(x: x, y: base + r * 0.8), radius: r, startAngle: 0, endAngle: .pi, clockwise: false)
                ctx.fillPath()
                ctx.fill(CGRect(x: x - 1.5, y: base + r * 1.8, width: 3, height: r * 0.5))
            }
            shikhara(960, 90, 300, 130)
            shikhara(800, 80, 190, 90)
            shikhara(1120, 80, 210, 96)
            shikhara(520, 60, 140, 70)
            shikhara(1420, 60, 160, 76)
            dome(660, 70, 36)
            dome(1270, 70, 40)
            dome(300, 50, 30)
            dome(1640, 50, 28)
            var rng = SeededRNG(state: 11)
            for _ in 0..<18 {
                let x = CGFloat.random(in: 0...1920, using: &rng)
                if abs(x - 960) < 560 { continue }
                let r = CGFloat.random(in: 26...58, using: &rng)
                ctx.fillEllipse(in: CGRect(x: x - r, y: 20, width: r * 2, height: r * 2.2))
            }
        }
    }

    static func diya() -> SKTexture {
        cached("diya") {
            texture(80, 40) { ctx in
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 2, y: 30))
                p.addQuadCurve(to: CGPoint(x: 78, y: 30), control: CGPoint(x: 40, y: -18))
                p.addLine(to: CGPoint(x: 64, y: 34))
                p.addLine(to: CGPoint(x: 16, y: 34))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.clip()
                linear(ctx, [rgb(0.25, 0.08, 0.03), rgb(0.75, 0.35, 0.12)], from: .zero, to: CGPoint(x: 0, y: 34))
            }
        }
    }

    static func flame() -> SKTexture {
        cached("flame") {
            texture(24, 40) { ctx in
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 12, y: 2))
                p.addQuadCurve(to: CGPoint(x: 12, y: 38), control: CGPoint(x: -6, y: 18))
                p.addQuadCurve(to: CGPoint(x: 12, y: 2), control: CGPoint(x: 30, y: 18))
                ctx.addPath(p)
                ctx.clip()
                radial(ctx, [.white, .white.a(0.6)], center: CGPoint(x: 12, y: 10), radius: 26)
            }
        }
    }

    static func lantern() -> SKTexture {
        cached("lantern") {
            texture(64, 80) { ctx in
                radial(ctx, [.white.a(0.5), .white.a(0)], center: CGPoint(x: 32, y: 40), radius: 32)
                let body = CGPath(roundedRect: CGRect(x: 22, y: 24, width: 20, height: 30), cornerWidth: 5, cornerHeight: 5, transform: nil)
                ctx.addPath(body)
                ctx.clip()
                linear(ctx, [.white, .white.a(0.7)], from: CGPoint(x: 0, y: 24), to: CGPoint(x: 0, y: 54))
            }
        }
    }

    static func rays() -> SKTexture {
        cached("rays") {
            texture(1024, 1024, blur: 6) { ctx in
                let c = CGPoint(x: 512, y: 512)
                var rng = SeededRNG(state: 5)
                for i in 0..<22 {
                    let a = CGFloat(i) / 22 * 2 * .pi + .random(in: -0.08...0.08, using: &rng)
                    let w = CGFloat.random(in: 0.03...0.08, using: &rng)
                    let p = CGMutablePath()
                    p.move(to: c)
                    p.addLine(to: CGPoint(x: c.x + cos(a - w) * 520, y: c.y + sin(a - w) * 520))
                    p.addLine(to: CGPoint(x: c.x + cos(a + w) * 520, y: c.y + sin(a + w) * 520))
                    p.closeSubpath()
                    ctx.saveGState()
                    ctx.addPath(p)
                    ctx.clip()
                    radial(ctx, [.white.a(0.9), .white.a(0)], center: c, radius: 512)
                    ctx.restoreGState()
                }
            }
        }
    }

    static func birds() -> SKTexture {
        cached("birds") {
            texture(220, 80) { ctx in
                ctx.setStrokeColor(NSColor.white.cgColor)
                ctx.setLineWidth(3)
                ctx.setLineCap(.round)
                for (x, y, s) in [(30.0, 40.0, 1.0), (80, 56, 0.8), (120, 30, 0.9), (170, 50, 0.7)] as [(CGFloat, CGFloat, CGFloat)] {
                    ctx.move(to: CGPoint(x: x - 16 * s, y: y + 8 * s))
                    ctx.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 8 * s, y: y + 10 * s))
                    ctx.addQuadCurve(to: CGPoint(x: x + 16 * s, y: y + 8 * s), control: CGPoint(x: x + 8 * s, y: y + 10 * s))
                }
                ctx.strokePath()
            }
        }
    }

    // MARK: Starry night

    static func aurora(seed: UInt64) -> SKTexture {
        var rng = SeededRNG(state: seed)
        let p1 = CGFloat.random(in: 0...6, using: &rng), p2 = CGFloat.random(in: 0...6, using: &rng)
        return texture(1920, 520, blur: 10) { ctx in
            var x: CGFloat = 0
            while x < 1920 {
                let h = 220 + 120 * sin(x / 1920 * 2 * .pi * 2 + p1) + 60 * sin(x / 1920 * 2 * .pi * 5 + p2)
                let base = 60 + 40 * sin(x / 1920 * 2 * .pi * 3 + p2)
                ctx.saveGState()
                ctx.clip(to: CGRect(x: x, y: base, width: 4, height: h))
                linear(ctx, [.white.a(0.9), .white.a(0.25), .white.a(0)], [0, 0.35, 1],
                       from: CGPoint(x: 0, y: base), to: CGPoint(x: 0, y: base + h))
                ctx.restoreGState()
                x += 4
            }
        }
    }

    static func milkyWay(seed: UInt64) -> SKTexture {
        var rng = SeededRNG(state: seed)
        return texture(1920, 600, blur: 1.2) { ctx in
            for _ in 0..<26 {
                let c = CGPoint(x: .random(in: 0...1920, using: &rng), y: 300 + .random(in: -90...90, using: &rng))
                radial(ctx, [.white.a(0.18), .white.a(0)], center: c, radius: .random(in: 80...200, using: &rng))
            }
            for _ in 0..<1400 {
                let x = CGFloat.random(in: 0...1920, using: &rng)
                let y = 300 + CGFloat.random(in: -1...1, using: &rng) * CGFloat.random(in: 0...200, using: &rng)
                let r = CGFloat.random(in: 0.5...1.6, using: &rng)
                ctx.setFillColor(NSColor.white.a(.random(in: 0.3...0.9, using: &rng)).cgColor)
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
            }
        }
    }

    static func tent(_ dark: NSColor, glow: NSColor) -> SKTexture {
        texture(240, 160) { ctx in
            let t = CGMutablePath()
            t.move(to: CGPoint(x: 10, y: 0))
            t.addLine(to: CGPoint(x: 120, y: 150))
            t.addLine(to: CGPoint(x: 230, y: 0))
            t.closeSubpath()
            fill(ctx, t, dark)
            let door = CGMutablePath()
            door.move(to: CGPoint(x: 92, y: 0))
            door.addLine(to: CGPoint(x: 120, y: 92))
            door.addLine(to: CGPoint(x: 148, y: 0))
            door.closeSubpath()
            ctx.saveGState()
            ctx.addPath(door)
            ctx.clip()
            radial(ctx, [glow, glow.a(0.5)], center: CGPoint(x: 120, y: 10), radius: 100)
            ctx.restoreGState()
        }
    }

    static func grain() -> CGImage {
        var rng = SeededRNG(state: 99)
        return image(256, 256) { ctx in
            for y in 0..<256 {
                for x in 0..<256 where CGFloat.random(in: 0...1, using: &rng) < 0.5 {
                    let v = CGFloat.random(in: 0...1, using: &rng)
                    ctx.setFillColor(NSColor(white: v, alpha: 0.5).cgColor)
                    ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
    }
}

import AppKit
import CoreImage
import SwiftUI

/// Five colours taken from the artwork, most prominent first.
struct ArtworkPalette: Equatable, Sendable {
    var colors: [Color]

    var primary: Color { colors[0] }
    var secondary: Color { colors[1] }
    var tertiary: Color { colors[2] }

    static let fallback = ArtworkPalette(colors: [
        Color(red: 0.42, green: 0.30, blue: 0.85),
        Color(red: 0.16, green: 0.45, blue: 0.85),
        Color(red: 0.80, green: 0.25, blue: 0.55),
        Color(red: 0.25, green: 0.20, blue: 0.55),
        Color(red: 0.10, green: 0.55, blue: 0.70)
    ])
}

enum PaletteExtractor {
    /// Picks the three most prominent hues of the image (weighted toward saturated,
    /// bright pixels) and makes them a little more vivid so they read as a glow.
    static func extract(from image: NSImage) -> ArtworkPalette {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .fallback }
        let size = 40
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: size, height: size,
                                      bitsPerComponent: 8, bytesPerRow: size * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))
            return true
        }
        guard drawn else { return .fallback }

        struct Bucket { var r = 0.0, g = 0.0, b = 0.0, weight = 0.0 }
        let hueBins = 12
        var buckets = [Bucket](repeating: Bucket(), count: hueBins + 1)   // last bin = greys

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let (h, s, v) = hsb(r, g, b)
            if v < 0.10 { continue }
            let grey = s < 0.18
            let bin = grey ? hueBins : min(hueBins - 1, Int(h * Double(hueBins)))
            let weight = (grey ? 0.2 : 0.35 + s) * (0.25 + v)
            buckets[bin].r += r * weight
            buckets[bin].g += g * weight
            buckets[bin].b += b * weight
            buckets[bin].weight += weight
        }

        let ranked = buckets.filter { $0.weight > 0 }.sorted { $0.weight > $1.weight }
        var colors: [(Double, Double, Double)] = ranked.prefix(5).map {
            vivid($0.r / $0.weight, $0.g / $0.weight, $0.b / $0.weight)
        }
        if colors.isEmpty { return .fallback }
        while colors.count < 5 {
            // Derive extra colours by rotating the hue of the strongest one.
            let base = colors[colors.count % max(1, min(colors.count, 2))]
            let (h, s, v) = hsb(base.0, base.1, base.2)
            let shifted = NSColor(hue: CGFloat((h + 0.06 * Double(colors.count)).truncatingRemainder(dividingBy: 1)),
                                  saturation: CGFloat(s), brightness: CGFloat(v * (colors.count.isMultiple(of: 2) ? 0.7 : 0.9)), alpha: 1)
                .usingColorSpace(.sRGB)!
            colors.append((Double(shifted.redComponent), Double(shifted.greenComponent), Double(shifted.blueComponent)))
        }
        let c = colors.map { Color(.sRGB, red: $0.0, green: $0.1, blue: $0.2, opacity: 1) }
        return ArtworkPalette(colors: c)
    }

    private static func hsb(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let color = NSColor(srgbRed: r, green: g, blue: b, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
        return (Double(h), Double(s), Double(v))
    }

    private static func vivid(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
        let (h, s, v) = hsb(r, g, b)
        let boosted = NSColor(hue: CGFloat(h),
                              saturation: CGFloat(s < 0.18 ? s : min(1, s * 1.25 + 0.05)),
                              brightness: CGFloat(min(1, max(v, 0.55) * 1.05)),
                              alpha: 1).usingColorSpace(.sRGB)!
        return (Double(boosted.redComponent), Double(boosted.greenComponent), Double(boosted.blueComponent))
    }
}

enum ArtworkLoader {
    /// A small, heavily blurred, saturated copy of the artwork. Drawn scaled up and rotating,
    /// it gives a soft moving background without blurring on the GPU every frame.
    static func backdrop(from image: NSImage) -> CGImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var ci = CIImage(cgImage: cg)
        let factor = 96 / max(ci.extent.width, ci.extent.height)
        ci = ci.transformed(by: CGAffineTransform(scaleX: factor, y: factor))
        let extent = ci.extent
        ci = ci.clampedToExtent()
            .applyingGaussianBlur(sigma: 9)
            .applyingGaussianBlur(sigma: 5)
            .cropped(to: extent)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.6,
                                                            kCIInputBrightnessKey: -0.02])
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(ci, from: extent)
    }

    static func download(_ url: URL) async -> Data? {
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// Fallback for tracks whose player doesn't expose artwork: the public iTunes Search API.
    static func itunesArtworkURL(for track: TrackInfo) async -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: "\(track.artist) \(LRCLibClient.cleanTitle(track.title))"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1")
        ]
        struct Response: Decodable {
            struct Item: Decodable { let artworkUrl100: String? }
            let results: [Item]
        }
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let decoded = try? JSONDecoder().decode(Response.self, from: data),
              let small = decoded.results.first?.artworkUrl100 else { return nil }
        return URL(string: small.replacingOccurrences(of: "100x100bb", with: "1000x1000bb"))
    }

    /// A generated gradient cover used by demo mode.
    static func demoArtwork() -> NSImage {
        let size = NSSize(width: 600, height: 600)
        return NSImage(size: size, flipped: false) { rect in
            let gradient = NSGradient(colors: [
                NSColor(srgbRed: 0.98, green: 0.45, blue: 0.30, alpha: 1),
                NSColor(srgbRed: 0.85, green: 0.20, blue: 0.55, alpha: 1),
                NSColor(srgbRed: 0.25, green: 0.18, blue: 0.65, alpha: 1)
            ])
            gradient?.draw(in: rect, angle: -60)
            NSColor(white: 1, alpha: 0.85).setStroke()
            for i in 0..<9 {
                let inset = CGFloat(i) * 26 + 60
                let ring = NSBezierPath(ovalIn: rect.insetBy(dx: inset, dy: inset))
                ring.lineWidth = i == 8 ? 10 : 1.2
                ring.stroke()
            }
            return true
        }
    }
}

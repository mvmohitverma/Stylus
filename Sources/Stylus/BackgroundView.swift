import SwiftUI

/// Living background: a flowing mesh gradient in the artwork's colours, two rotating copies
/// of the blurred artwork, and glow spots that drift and breathe. Crossfades between songs.
struct BackgroundView: View {
    let backdrop: CGImage?
    let version: Int
    let palette: ArtworkPalette
    let isPlaying: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                BackdropLayer(backdrop: backdrop, palette: palette)
                    .id(version)
                    .transition(.opacity)
                // Legibility: darker towards the edges, and dimmer while paused.
                RadialGradient(colors: [.black.opacity(0.05), .black.opacity(0.6)],
                               center: .center, startRadius: 0,
                               endRadius: max(geo.size.width, geo.size.height) * 0.75)
                Color.black.opacity(isPlaying ? 0.24 : 0.45)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .animation(.easeInOut(duration: 1.8), value: version)
        .animation(.easeInOut(duration: 0.9), value: isPlaying)
        .ignoresSafeArea()
    }
}

private struct BackdropLayer: View {
    let backdrop: CGImage?
    let palette: ArtworkPalette

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let diagonal = (w * w + h * h).squareRoot()
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36_000)
                ZStack {
                    MeshGradient(width: 3, height: 3, points: Self.meshPoints(t), colors: meshColors(t))

                    if let backdrop {
                        let art = Image(decorative: backdrop, scale: 1)
                        art.resizable()
                            .interpolation(.high)
                            .frame(width: diagonal * 1.25, height: diagonal * 1.25)
                            .mask(Self.feather(diagonal * 1.25))
                            .rotationEffect(.degrees(t * 6))
                            .opacity(0.42)
                        art.resizable()
                            .interpolation(.high)
                            .frame(width: diagonal * 0.8, height: diagonal * 0.8)
                            .mask(Self.feather(diagonal * 0.8))
                            .rotationEffect(.degrees(-t * 9 + 140))
                            .offset(x: w * 0.2 * cos(t * 0.11), y: h * 0.18 * sin(t * 0.14))
                            .opacity(0.22)
                            .blendMode(.plusLighter)
                    }

                    glow(palette.colors[0], size: w * 0.95,
                         x: w * (0.28 + 0.10 * sin(t * 0.21)), y: h * (0.32 + 0.12 * cos(t * 0.17)),
                         strength: 0.32 + 0.14 * sin(t * 0.9))
                    glow(palette.colors[1], size: w * 0.8,
                         x: w * (0.74 + 0.09 * cos(t * 0.19)), y: h * (0.68 + 0.10 * sin(t * 0.23)),
                         strength: 0.26 + 0.12 * sin(t * 0.75 + 2))
                    glow(palette.colors[2], size: w * 0.6,
                         x: w * (0.55 + 0.18 * sin(t * 0.13 + 1)), y: h * (0.2 + 0.15 * sin(t * 0.29)),
                         strength: 0.2 + 0.1 * sin(t * 1.1 + 4))
                }
                .frame(width: w, height: h)
            }
        }
    }

    /// Fades a square layer out to a soft circle, so rotating it never shows an edge.
    private static func feather(_ size: CGFloat) -> RadialGradient {
        RadialGradient(stops: [
            .init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)
        ], center: .center, startRadius: 0, endRadius: size / 2)
    }

    private func glow(_ color: Color, size: CGFloat, x: CGFloat, y: CGFloat, strength: Double) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(strength), color.opacity(strength * 0.4), color.opacity(0)],
                                 center: .center, startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
            .position(x: x, y: y)
            .blendMode(.plusLighter)
    }

    private func meshColors(_ t: Double) -> [Color] {
        let c = palette.colors
        let dark = { (color: Color, amount: Double) in color.mix(with: .black, by: amount) }
        let flow = 0.5 + 0.5 * sin(t * 0.35)
        return [
            dark(c[3], 0.55), dark(c[1], 0.3), dark(c[4], 0.6),
            dark(c[2], 0.35), c[0].mix(with: c[1], by: flow), dark(c[3], 0.25),
            dark(c[4], 0.5), dark(c[0], 0.35), dark(c[2], 0.6)
        ]
    }

    private static func meshPoints(_ t: Double) -> [SIMD2<Float>] {
        func f(_ v: Double) -> Float { Float(v) }
        let a = 0.14
        return [
            [0, 0], [f(0.5 + a * sin(t * 0.31)), 0], [1, 0],
            [0, f(0.5 + a * cos(t * 0.27))],
            [f(0.5 + 0.2 * sin(t * 0.23)), f(0.5 + 0.2 * cos(t * 0.29))],
            [1, f(0.5 + a * sin(t * 0.35 + 1))],
            [0, 1], [f(0.5 + a * cos(t * 0.33 + 2)), 1], [1, 1]
        ]
    }
}

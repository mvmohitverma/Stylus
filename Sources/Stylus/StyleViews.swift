import SwiftUI

// MARK: - Shared helpers

/// Runs `content` every frame with the playback position (slightly ahead, so words light up on the beat).
struct SongClock<Content: View>: View {
    @ObservedObject var model: NowPlayingModel
    @ViewBuilder let content: (Double) -> Content

    var body: some View {
        TimelineView(.animation(paused: !model.isPlaying)) { context in
            content(model.position(at: context.date) + 0.15)
        }
    }
}

/// Handwritten lyrics for a style, with graceful fallbacks when there are no synced lyrics.
struct HandLyrics: View {
    enum Layout { case journal, sky }

    @ObservedObject var model: NowPlayingModel
    let layout: Layout
    let size: CGFloat
    var ink: Color = .white
    var centered = true
    var maxWidth: CGFloat = 1000

    var body: some View {
        let key = "\(model.track?.id ?? "")|\(model.lyrics.kind)"
        ZStack {
            switch model.lyrics {
            case .synced(let lines):
                SongClock(model: model) { time in
                    switch layout {
                    case .journal:
                        JournalLyrics(lines: lines, time: time, size: size, ink: ink, glow: model.palette.primary,
                                      centered: centered, maxWidth: maxWidth)
                    case .sky:
                        SkyLyrics(lines: lines, time: time, size: size, ink: ink, glow: model.palette.primary)
                    }
                }
            case .plain(let lines):
                VStack(spacing: size * 0.1) {
                    ForEach(Array(lines.prefix(4).enumerated()), id: \.offset) { _, line in
                        Text(line).font(HandFont.font(for: line, size: size * 0.7))
                    }
                    Text("(lyrics aren't time-synced for this song)")
                        .font(.system(size: size * 0.22, weight: .medium, design: .rounded))
                        .opacity(0.5)
                }
                .foregroundStyle(ink)
                .multilineTextAlignment(centered ? .center : .leading)
            case .loading:
                LoadingDots(size: size * 0.3)
            default:
                if let title = model.track?.title {
                    InkWord(text: title, size: size * 1.1, progress: 1, ghost: 0, ink: ink.opacity(0.9),
                            glow: model.palette.primary)
                }
            }
        }
        .id(key)
        .transition(.blurFade)
        .animation(.easeInOut(duration: 0.9), value: key)
    }
}

/// Small artwork + title + progress, for styles where the scene is the star.
struct NowPlayingChip: View {
    @ObservedObject var model: NowPlayingModel
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 18 * scale) {
            Group {
                if let artwork = model.artwork {
                    Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Color.white.opacity(0.1)
                }
            }
            .frame(width: 92 * scale, height: 92 * scale)
            .clipShape(RoundedRectangle(cornerRadius: 12 * scale, style: .continuous))
            .shadow(color: model.palette.primary.opacity(0.7), radius: 18 * scale)
            .id(model.artworkVersion)
            .transition(.scale(scale: 0.8).combined(with: .opacity))

            VStack(alignment: .leading, spacing: 5 * scale) {
                Text(model.track?.title ?? "")
                    .font(.system(size: 24 * scale, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(model.track?.artist ?? "")
                    .font(.system(size: 17 * scale, weight: .medium, design: .rounded))
                    .opacity(0.7)
                    .lineLimit(1)
                ProgressBar(model: model, scale: scale * 0.8)
                    .frame(width: 300 * scale)
            }
            .id(model.track?.id)
            .transition(.blurFade)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 10)
        .animation(.easeInOut(duration: 0.8), value: model.artworkVersion)
    }
}

struct MoodBadge: View {
    let mood: Mood
    let automatic: Bool
    let scale: CGFloat

    var body: some View {
        Label(automatic ? "\(mood.title) · auto" : mood.title, systemImage: mood.symbol)
            .font(.system(size: 14 * scale, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.75))
            .padding(.horizontal, 14 * scale)
            .padding(.vertical, 7 * scale)
            .background(.ultraThinMaterial.opacity(0.6), in: Capsule())
            .contentTransition(.opacity)
    }
}

// MARK: - Cinema: the mood scene with lyrics living inside it

struct CinemaStyleView: View {
    @ObservedObject var model: NowPlayingModel
    let mood: Mood
    let automatic: Bool
    let scale: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack {
                MoodSceneView(mood: mood, palette: model.palette, isPlaying: model.isPlaying)
                    .id("\(mood.rawValue)-\(model.artworkVersion)")
                    .transition(.opacity)

                LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .center)

                if mood == .roadTrip {
                    HandLyrics(model: model, layout: .sky, size: 74 * scale)
                } else {
                    HandLyrics(model: model, layout: .journal, size: 72 * scale, maxWidth: geo.size.width * 0.75)
                        .frame(maxWidth: .infinity)
                        .frame(height: geo.size.height * 0.62)
                        .frame(maxHeight: .infinity, alignment: .top)
                }

                FilmFinish()

                VStack {
                    HStack(alignment: .top) {
                        ClockView(size: 70 * scale, palette: model.palette)
                        Spacer()
                        MoodBadge(mood: mood, automatic: automatic, scale: scale)
                    }
                    Spacer()
                    HStack {
                        NowPlayingChip(model: model, scale: scale)
                        Spacer()
                    }
                }
                .padding(.horizontal, 60 * scale)
                .padding(.vertical, 46 * scale)
            }
            .animation(.easeInOut(duration: 1.4), value: mood)
            .animation(.easeInOut(duration: 1.4), value: model.artworkVersion)
        }
    }
}

// MARK: - Ink: a page of handwriting over the album's light

struct InkStyleView: View {
    @ObservedObject var model: NowPlayingModel
    let scale: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack {
                BackgroundView(backdrop: model.backdrop, version: model.artworkVersion,
                               palette: model.palette, isPlaying: model.isPlaying)
                Color.black.opacity(0.25)
                HandLyrics(model: model, layout: .journal, size: 92 * scale,
                           ink: Color(red: 1, green: 0.97, blue: 0.9), maxWidth: geo.size.width * 0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: -20 * scale)
                FilmFinish(grain: 0.09, vignette: 0.55)
                VStack {
                    HStack(alignment: .top) {
                        NowPlayingChip(model: model, scale: scale)
                        Spacer()
                        ClockView(size: 70 * scale, palette: model.palette)
                    }
                    Spacer()
                }
                .padding(.horizontal, 60 * scale)
                .padding(.vertical, 46 * scale)
            }
        }
    }
}

// MARK: - Aura: big artwork with a living glow, scrolling lyrics

struct AuraStyleView: View {
    @ObservedObject var model: NowPlayingModel
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        ZStack {
            BackgroundView(backdrop: model.backdrop, version: model.artworkVersion,
                           palette: model.palette, isPlaying: model.isPlaying)
            HStack(alignment: .center, spacing: 90 * scale) {
                VStack(alignment: .leading, spacing: 0) {
                    ClockView(size: 150 * scale, palette: model.palette)
                    Spacer(minLength: 30 * scale)
                    NowPlayingCard(model: model, scale: scale)
                }
                .frame(width: size.width * 0.32, alignment: .leading)

                LyricsPanel(model: model, fontSize: 52 * scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 90 * scale)
            .padding(.vertical, 70 * scale)
            FilmFinish(grain: 0.05, vignette: 0.4)
        }
    }
}

// MARK: - Clock: a huge clock floating in a softened mood scene

struct ClockStyleView: View {
    @ObservedObject var model: NowPlayingModel
    let mood: Mood
    let scale: CGFloat

    var body: some View {
        ZStack {
            MoodSceneView(mood: mood, palette: model.palette, isPlaying: model.isPlaying)
                .id("\(mood.rawValue)-\(model.artworkVersion)")
                .blur(radius: 26)
                .scaleEffect(1.08)
                .transition(.opacity)
            Color.black.opacity(0.35)
            VStack(spacing: 40 * scale) {
                ClockView(size: 300 * scale, palette: model.palette, alignment: .center)
                HandLyrics(model: model, layout: .journal, size: 50 * scale, maxWidth: 1100 * scale)
                    .frame(height: 260 * scale)
            }
            FilmFinish(grain: 0.06, vignette: 0.6)
            VStack {
                Spacer()
                NowPlayingChip(model: model, scale: scale * 0.9)
            }
            .padding(46 * scale)
        }
        .animation(.easeInOut(duration: 1.4), value: model.artworkVersion)
    }
}

// MARK: - Vinyl: a walnut record player, needle tracking the song

struct VinylStyleView: View {
    @ObservedObject var model: NowPlayingModel
    let size: CGSize
    let scale: CGFloat

    var body: some View {
        let deck = min(size.height * 0.7, size.width * 0.4)
        // The plinth is 1.18 decks wide and starts 0.12 in, so the column must be 1.3 to contain it.
        let deckColumn = deck * 1.3
        let textWidth = size.width - 160 * scale - deckColumn - 70 * scale
        ZStack {
            BackgroundView(backdrop: model.backdrop, version: model.artworkVersion,
                           palette: model.palette, isPlaying: model.isPlaying)
            Color.black.opacity(0.3)
            // Warm lamp light from the top-left.
            RadialGradient(colors: [Color(red: 1, green: 0.8, blue: 0.55).opacity(0.22), .clear],
                           center: UnitPoint(x: 0.15, y: 0.05), startRadius: 0, endRadius: size.width * 0.7)
                .blendMode(.plusLighter)

            HStack(spacing: 70 * scale) {
                ZStack(alignment: .leading) {
                    // The sleeve, leaning behind the deck.
                    Group {
                        if let artwork = model.artwork {
                            Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                        } else { Color.white.opacity(0.1) }
                    }
                    .frame(width: deck * 0.78, height: deck * 0.78)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .shadow(color: .black.opacity(0.6), radius: 30, x: 10, y: 20)
                    .rotationEffect(.degrees(-7))
                    .offset(x: -deck * 0.2, y: -deck * 0.1)
                    .id(model.artworkVersion)
                    .transition(.move(edge: .leading).combined(with: .opacity))

                    TurntableDeck(model: model, side: deck)
                        .offset(x: deck * 0.12)
                }
                .frame(width: deckColumn, height: deck, alignment: .leading)

                VStack(alignment: .leading, spacing: 26 * scale) {
                    ClockView(size: 64 * scale, palette: model.palette)
                    VStack(alignment: .leading, spacing: 4 * scale) {
                        Text(model.track?.title ?? "")
                            .font(HandFont.font(for: model.track?.title ?? "", size: 46 * scale))
                        Text(model.track?.artist ?? "")
                            .font(.system(size: 19 * scale, weight: .medium, design: .rounded))
                            .opacity(0.65)
                    }
                    .foregroundStyle(.white)
                    .id(model.track?.id)
                    .transition(.blurFade)
                    HandLyrics(model: model, layout: .journal, size: 52 * scale, centered: false,
                               maxWidth: textWidth)
                        .frame(height: size.height * 0.4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 80 * scale)
            FilmFinish(grain: 0.08, vignette: 0.6)
        }
        .animation(.spring(response: 0.9, dampingFraction: 0.85), value: model.artworkVersion)
    }
}

struct TurntableDeck: View {
    @ObservedObject var model: NowPlayingModel
    let side: CGFloat

    var body: some View {
        let w = side * 1.18, h = side
        let center = CGPoint(x: h * 0.5, y: h * 0.5)
        let radius = h * 0.42
        let pivot = CGPoint(x: w * 0.87, y: h * 0.15)
        let arm = h * 0.7
        ZStack(alignment: .topLeading) {
            // Walnut plinth.
            RoundedRectangle(cornerRadius: h * 0.04, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.21, blue: 0.12), Color(red: 0.22, green: 0.12, blue: 0.07)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(WoodGrain().clipShape(RoundedRectangle(cornerRadius: h * 0.04, style: .continuous)))
                .overlay(RoundedRectangle(cornerRadius: h * 0.04, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.25), .black.opacity(0.4)], startPoint: .top, endPoint: .bottom),
                                  lineWidth: 2))
                .frame(width: w, height: h)
                .shadow(color: .black.opacity(0.7), radius: 40, y: 30)

            // Brass speed dial and lamp.
            Circle()
                .fill(AngularGradient(colors: [Color(red: 0.95, green: 0.8, blue: 0.5), Color(red: 0.55, green: 0.4, blue: 0.2),
                                               Color(red: 0.95, green: 0.8, blue: 0.5)], center: .center))
                .frame(width: h * 0.08, height: h * 0.08)
                .shadow(radius: 4)
                .position(x: w * 0.9, y: h * 0.86)
            Circle()
                .fill(model.isPlaying ? Color(red: 1, green: 0.35, blue: 0.2) : .black.opacity(0.4))
                .frame(width: h * 0.018, height: h * 0.018)
                .shadow(color: .red.opacity(model.isPlaying ? 0.9 : 0), radius: 6)
                .position(x: w * 0.79, y: h * 0.86)

            // Platter with strobe dots, then the record.
            SongClock(model: model) { time in
                let angle = Angle.degrees(time * 200)
                ZStack {
                    Circle().fill(Color(white: 0.12))
                        .frame(width: radius * 2.12, height: radius * 2.12)
                        .shadow(color: .black.opacity(0.7), radius: 14, y: 8)
                    StrobeRing().frame(width: radius * 2.12, height: radius * 2.12).rotationEffect(angle)
                    Record(artwork: model.artwork, tint: model.palette.primary)
                        .frame(width: radius * 2, height: radius * 2)
                        .rotationEffect(angle)
                    // Fixed sheen: light doesn't rotate with the record.
                    Circle()
                        .fill(AngularGradient(colors: [.clear, .white.opacity(0.13), .clear, .clear, .white.opacity(0.09), .clear],
                                              center: .center, angle: .degrees(30)))
                        .frame(width: radius * 2, height: radius * 2)
                        .blendMode(.plusLighter)
                    Circle().fill(Color(white: 0.8)).frame(width: h * 0.016, height: h * 0.016)
                }
            }
            .frame(width: radius * 2.12, height: radius * 2.12)
            .position(center)

            // Tonearm, swinging across the record as the song plays.
            SongClock(model: model) { time in
                let duration = max(1, model.track?.duration ?? 1)
                let progress = min(1, max(0, time / duration))
                let onRecord = model.track != nil
                let start = Self.angle(pivot: pivot, arm: arm, center: center, targetRadius: radius * 0.93)
                let end = Self.angle(pivot: pivot, arm: arm, center: center, targetRadius: radius * 0.5)
                let degrees = onRecord ? start + (end - start) * progress : -4
                Tonearm(length: arm, size: h)
                    .rotationEffect(.degrees(degrees), anchor: UnitPoint(x: 0.5, y: 0.12))
                    .frame(width: h * 0.12, height: arm * 1.14)
                    .position(x: pivot.x, y: pivot.y + arm * 1.14 * 0.38)
                    .animation(.spring(response: 1.4, dampingFraction: 0.8), value: onRecord)
            }
        }
        .frame(width: w, height: h)
    }

    /// Arm angle (clockwise from straight down) at which the stylus sits `targetRadius` from the record's centre.
    static func angle(pivot: CGPoint, arm: CGFloat, center: CGPoint, targetRadius: CGFloat) -> Double {
        var best = 0.0, bestError = CGFloat.infinity
        for step in 0...900 {
            let theta = Double(step) / 10
            let r = theta * .pi / 180
            let tip = CGPoint(x: pivot.x - arm * CGFloat(Foundation.sin(r)), y: pivot.y + arm * CGFloat(Foundation.cos(r)))
            let error = abs(hypot(tip.x - center.x, tip.y - center.y) - targetRadius)
            if error < bestError { bestError = error; best = theta }
        }
        return best
    }
}

private struct WoodGrain: View {
    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRNG(state: 77)
            for i in 0..<90 {
                var path = Path()
                let y0 = CGFloat(i) / 90 * size.height
                path.move(to: CGPoint(x: 0, y: y0))
                var x: CGFloat = 0
                let amp = CGFloat.random(in: 2...9, using: &rng)
                let freq = CGFloat.random(in: 0.004...0.012, using: &rng)
                let phase = CGFloat.random(in: 0...6, using: &rng)
                while x <= size.width {
                    path.addLine(to: CGPoint(x: x, y: y0 + amp * sin(x * freq + phase)))
                    x += 8
                }
                ctx.stroke(path, with: .color(.black.opacity(.random(in: 0.05...0.2, using: &rng))),
                           lineWidth: .random(in: 0.5...2.2, using: &rng))
            }
        }
        .blendMode(.multiply)
    }
}

private struct StrobeRing: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = size.width / 2 - 4
            for i in 0..<120 {
                let a = Double(i) / 120 * 2 * .pi
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.6, y: p.y - 1.6, width: 3.2, height: 3.2)),
                         with: .color(.white.opacity(0.35)))
            }
        }
    }
}

private struct Record: View {
    let artwork: NSImage?
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let d = geo.size.width
            ZStack {
                Circle().fill(Color(white: 0.04))
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    var r = size.width * 0.2
                    var i = 0
                    while r < size.width / 2 - 3 {
                        let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(i % 9 == 0 ? 0.08 : 0.035)), lineWidth: 0.8)
                        r += 2.4
                        i += 1
                    }
                }
                // A coloured reflection of the room's light.
                Circle()
                    .fill(AngularGradient(colors: [tint.opacity(0.25), .clear, tint.opacity(0.18), .clear, tint.opacity(0.25)],
                                          center: .center))
                    .blendMode(.plusLighter)
                Group {
                    if let artwork {
                        Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        tint
                    }
                }
                .frame(width: d * 0.36, height: d * 0.36)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.4), lineWidth: 2))
                Circle().fill(.black).frame(width: d * 0.02, height: d * 0.02)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct Tonearm: View {
    let length: CGFloat
    let size: CGFloat

    var body: some View {
        let metal = LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.85)],
                                   startPoint: .leading, endPoint: .trailing)
        let total = length * 1.14
        ZStack(alignment: .top) {
            // Counterweight above the pivot.
            RoundedRectangle(cornerRadius: size * 0.012)
                .fill(LinearGradient(colors: [Color(white: 0.3), Color(white: 0.1)], startPoint: .leading, endPoint: .trailing))
                .frame(width: size * 0.055, height: size * 0.07)
            // Pivot base.
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.9), Color(white: 0.35)], center: .topLeading, startRadius: 0, endRadius: size * 0.08))
                .frame(width: size * 0.1, height: size * 0.1)
                .offset(y: total * 0.12 - size * 0.05)
                .shadow(color: .black.opacity(0.6), radius: 6, y: 4)
            // Arm tube.
            Capsule().fill(metal)
                .frame(width: size * 0.014, height: length)
                .offset(y: total * 0.12)
                .shadow(color: .black.opacity(0.55), radius: 5, x: 6, y: 10)
            // Headshell with stylus.
            RoundedRectangle(cornerRadius: size * 0.008)
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.04, height: size * 0.075)
                .rotationEffect(.degrees(18))
                .offset(y: total * 0.12 + length - size * 0.02)
                .shadow(color: .black.opacity(0.6), radius: 4, y: 6)
        }
        .frame(width: size * 0.12, height: total, alignment: .top)
    }
}

// MARK: - Style picker

struct StylePickerBar: View {
    @ObservedObject var store: StyleStore
    let detected: Mood
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(VisualStyle.allCases.enumerated()), id: \.element) { index, style in
                Button {
                    withAnimation(.easeInOut(duration: 0.9)) { store.style = style }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: style.symbol).font(.system(size: 17, weight: .semibold))
                        Text(style.title).font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .frame(width: 64, height: 50)
                    .foregroundStyle(store.style == style ? .black : .white.opacity(0.85))
                    .background {
                        if store.style == style {
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.9))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(style.title) (⌘\(index + 1))")
            }
            Divider().frame(height: 34).overlay(.white.opacity(0.25)).padding(.horizontal, 6)
            Menu {
                Button("Auto (\(detected.title))") { store.moodOverride = nil }
                Divider()
                ForEach(Mood.allCases) { mood in
                    Button { store.moodOverride = mood } label: { Label(mood.title, systemImage: mood.symbol) }
                }
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: (store.moodOverride ?? detected).symbol).font(.system(size: 17, weight: .semibold))
                    Text(store.moodOverride == nil ? "Auto mood" : (store.moodOverride?.title ?? ""))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                }
                .frame(width: 84, height: 50)
                .foregroundStyle(.white.opacity(0.85))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.15)))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
        .environment(\.colorScheme, .dark)
    }
}

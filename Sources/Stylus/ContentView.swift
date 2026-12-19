import SwiftUI

struct ContentView: View {
    @ObservedObject var model: NowPlayingModel
    @ObservedObject var store: StyleStore
    @State private var lastMove = Date.distantPast
    @State private var pickerVisible = true
    @State private var hoveringPicker = false

    var body: some View {
        GeometryReader { geo in
            let scale = max(0.55, min(geo.size.width / 1600, geo.size.height / 1000))
            let mood = store.moodOverride ?? model.detectedMood
            ZStack {
                Color.black
                if model.track != nil {
                    styleView(size: geo.size, scale: scale, mood: mood)
                        .id(store.style)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 1.06)),
                            removal: .opacity.combined(with: .scale(scale: 0.96))))
                } else {
                    ZStack {
                        BackgroundView(backdrop: nil, version: 0, palette: model.palette, isPlaying: false)
                        IdleView(message: model.message, palette: model.palette, scale: scale)
                        FilmFinish(grain: 0.05, vignette: 0.5)
                    }
                    .transition(.blurFade)
                }

                VStack {
                    Spacer()
                    StylePickerBar(store: store, detected: model.detectedMood, scale: scale)
                        .onHover { hoveringPicker = $0 }
                        .padding(.bottom, 28)
                        .opacity(pickerVisible ? 1 : 0)
                        .offset(y: pickerVisible ? 0 : 30)
                        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: pickerVisible)
                }
            }
            .animation(.easeInOut(duration: 1.0), value: store.style)
            .animation(.easeInOut(duration: 0.9), value: model.track == nil)
            .onContinuousHover { phase in
                if case .active = phase {
                    lastMove = Date()
                    if !pickerVisible { pickerVisible = true }
                }
            }
            .task {
                lastMove = Date()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    let idle = Date().timeIntervalSince(lastMove) > 3
                    if idle && pickerVisible && !hoveringPicker { pickerVisible = false }
                }
            }
        }
        .frame(minWidth: 960, minHeight: 600)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func styleView(size: CGSize, scale: CGFloat, mood: Mood) -> some View {
        switch store.style {
        case .cinema: CinemaStyleView(model: model, mood: mood, automatic: store.moodOverride == nil, scale: scale)
        case .ink: InkStyleView(model: model, scale: scale)
        case .aura: AuraStyleView(model: model, size: size, scale: scale)
        case .vinyl: VinylStyleView(model: model, size: size, scale: scale)
        case .clock: ClockStyleView(model: model, mood: mood, scale: scale)
        }
    }
}

// MARK: - Clock

struct ClockView: View {
    let size: CGFloat
    var palette: ArtworkPalette = .fallback
    var alignment: HorizontalAlignment = .leading

    private static let uses12Hour: Bool = {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }()

    private static func parts(_ date: Date) -> (hours: String, minutes: String) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        var h = c.hour ?? 0
        if uses12Hour { h = h % 12 == 0 ? 12 : h % 12 }
        return (uses12Hour ? String(h) : String(format: "%02d", h), String(format: "%02d", c.minute ?? 0))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let p = Self.parts(context.date)
            let tick = Calendar.current.component(.second, from: context.date) % 2 == 0
            VStack(alignment: alignment, spacing: size * 0.04) {
                HStack(spacing: size * 0.01) {
                    Text(p.hours).contentTransition(.numericText())
                    Text(":")
                        .opacity(tick ? 0.9 : 0.4)
                        .offset(y: -size * 0.05)
                    Text(p.minutes).contentTransition(.numericText())
                }
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.78)],
                                                startPoint: .top, endPoint: .bottom))
                .shadow(color: palette.primary.opacity(0.55), radius: size * 0.3)
                .animation(.spring(response: 0.7, dampingFraction: 0.78), value: p.minutes)
                .animation(.spring(response: 0.7, dampingFraction: 0.78), value: p.hours)
                .animation(.easeInOut(duration: 0.95), value: tick)

                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.system(size: size * 0.16, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.leading, alignment == .leading ? size * 0.04 : 0)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .animation(.easeInOut(duration: 1.5), value: palette)
    }
}

// MARK: - Now playing card

struct NowPlayingCard: View {
    @ObservedObject var model: NowPlayingModel
    let scale: CGFloat

    var body: some View {
        let side = 360 * scale
        let corner = 24 * scale
        VStack(alignment: .leading, spacing: 24 * scale) {
            ZStack {
                ArtworkGlow(palette: model.palette, isPlaying: model.isPlaying, side: side)

                ZStack {
                    if let artwork = model.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: side, height: side)
                            .id(model.artworkVersion)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.86).combined(with: .opacity),
                                removal: .scale(scale: 1.08).combined(with: .opacity)))
                    } else {
                        ZStack {
                            Rectangle().fill(.white.opacity(0.08))
                            Image(systemName: "music.note")
                                .font(.system(size: side * 0.3, weight: .light))
                                .foregroundStyle(.white.opacity(0.4))
                        }
                        .transition(.opacity)
                    }
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(.white.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 30 * scale, y: 16 * scale)
            }
            .frame(width: side, height: side)
            .scaleEffect(model.isPlaying ? 1 : 0.9)
            .animation(.spring(response: 0.7, dampingFraction: 0.72), value: model.isPlaying)
            .animation(.spring(response: 0.9, dampingFraction: 0.85), value: model.artworkVersion)

            VStack(alignment: .leading, spacing: 6 * scale) {
                Text(model.track?.title ?? "")
                    .font(.system(size: 32 * scale, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(model.track?.artist ?? "")
                    .font(.system(size: 22 * scale, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            .id(model.track?.id)
            .transition(.blurFade)

            ProgressBar(model: model, scale: scale)
                .frame(width: side)

            if let source = model.track?.source {
                Label(model.isPlaying ? "Playing from \(source.displayName)" : "Paused · \(source.displayName)",
                      systemImage: model.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 14 * scale, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
                    .symbolEffect(.variableColor.iterative, isActive: model.isPlaying)
                    .contentTransition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.8), value: model.track?.id)
    }
}

/// A soft halo behind the artwork in its own colours: it slowly rotates and breathes
/// while playing, and settles down when paused.
private struct ArtworkGlow: View {
    let palette: ArtworkPalette
    let isPlaying: Bool
    let side: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36_000)
            let breathe = 0.5 + 0.5 * sin(t * 1.35)
            RoundedRectangle(cornerRadius: side * 0.12, style: .continuous)
                .fill(AngularGradient(colors: palette.colors + [palette.colors[0]],
                                      center: .center, angle: .degrees(t * 24)))
                .frame(width: side, height: side)
                .scaleEffect(isPlaying ? 1.03 + 0.07 * breathe : 0.98)
                .blur(radius: side * 0.15)
                .opacity(isPlaying ? 0.6 + 0.35 * breathe : 0.4)
        }
        .animation(.easeInOut(duration: 1.5), value: palette)
        .animation(.easeInOut(duration: 0.8), value: isPlaying)
    }
}

struct ProgressBar: View {
    @ObservedObject var model: NowPlayingModel
    let scale: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.isPlaying)) { context in
            let position = model.position(at: context.date)
            let duration = model.track?.duration ?? 0
            let fraction = duration > 0 ? min(1, position / duration) : 0
            VStack(spacing: 8 * scale) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.16))
                        Capsule()
                            .fill(.white.opacity(0.92))
                            .frame(width: max(6 * scale, geo.size.width * fraction))
                            .shadow(color: model.palette.primary.opacity(0.9), radius: 8 * scale)
                    }
                }
                .frame(height: 6 * scale)
                HStack {
                    Text(Self.format(position))
                    Spacer()
                    Text("-" + Self.format(max(0, duration - position)))
                }
                .font(.system(size: 13 * scale, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.55))
            }
        }
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct IdleView: View {
    let message: String?
    let palette: ArtworkPalette
    let scale: CGFloat

    var body: some View {
        VStack(spacing: 28 * scale) {
            ClockView(size: 240 * scale, palette: palette, alignment: .center)
            if let message {
                Text(message)
                    .font(.system(size: 22 * scale, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 700 * scale)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

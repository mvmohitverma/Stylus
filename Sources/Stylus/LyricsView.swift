import SwiftUI

struct LyricsPanel: View {
    @ObservedObject var model: NowPlayingModel
    let fontSize: CGFloat

    private struct ContentKey: Hashable {
        let track: String?
        let kind: Int
    }

    var body: some View {
        let key = ContentKey(track: model.track?.id, kind: model.lyrics.kind)
        ZStack(alignment: .leading) {
            content
                .id(key)
                .transition(.blurFade)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.9), value: key)
    }

    @ViewBuilder private var content: some View {
        switch model.lyrics {
        case .synced(let lines):
            SyncedLyricsView(lines: lines, model: model, fontSize: fontSize)
        case .plain(let lines):
            PlainLyricsView(lines: lines, fontSize: fontSize)
        case .loading:
            LoadingDots(size: fontSize * 0.32)
        case .instrumental:
            placeholder("♪  Instrumental")
        case .notFound:
            placeholder("No lyrics for this one")
        case .failed(let reason):
            placeholder("Couldn't load lyrics", detail: reason)
        case .idle:
            Color.clear
        }
    }

    private func placeholder(_ text: String, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(text)
                .font(.system(size: fontSize * 0.85, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
            if let detail {
                Text(detail)
                    .font(.system(size: fontSize * 0.35, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Synced

struct SyncedLyricsView: View {
    let lines: [LyricLine]
    @ObservedObject var model: NowPlayingModel
    let fontSize: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !model.isPlaying)) { context in
            // A small lead feels more "in time" than landing exactly on the timestamp.
            LyricsStage(lines: lines, time: model.position(at: context.date) + 0.15, fontSize: fontSize)
        }
    }
}

/// Lays all lines out in a column and slides the column so the current line sits at a
/// fixed anchor. Each line follows with a slightly later spring, so lines ripple into place.
struct LyricsStage: View {
    let lines: [LyricLine]
    let time: Double
    let fontSize: CGFloat

    @State private var heights: [Int: CGFloat] = [:]

    var body: some View {
        let current = lines.lastIndex { $0.start <= time } ?? -1
        let focus = max(0, current)
        let spacing = fontSize * 0.62
        GeometryReader { geo in
            let anchor = geo.size.height * 0.36
            let scroll = (0..<focus).reduce(CGFloat(0)) { sum, i in
                sum + (heights[lines[i].id] ?? fontSize * 1.3) + spacing
            }
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(lines) { line in
                    let distance = line.id - current
                    LyricLineRow(line: line,
                                 time: distance == 0 ? time : nil,
                                 distance: distance,
                                 fontSize: fontSize)
                        .equatable()
                        .background {
                            GeometryReader { g in
                                Color.clear.preference(key: LineHeightsKey.self, value: [line.id: g.size.height])
                            }
                        }
                        .offset(y: anchor - scroll)
                        .animation(.spring(response: 0.8, dampingFraction: 0.82)
                                    .delay(Self.stagger(line.id - focus)),
                                   value: focus)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .onPreferenceChange(LineHeightsKey.self) { heights = $0 }
        }
        .mask(
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.14),
                .init(color: .black, location: 0.8),
                .init(color: .clear, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        )
    }

    /// Lines above the current one move first; those below follow in a wave.
    private static func stagger(_ offset: Int) -> Double {
        offset < -1 ? 0 : min(0.4, Double(offset + 1) * 0.05)
    }
}

private struct LineHeightsKey: PreferenceKey {
    static let defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue()) { $1 }
    }
}

struct LyricLineRow: View, Equatable {
    let line: LyricLine
    /// Only the active line gets a time; other rows stay equal across frames and are skipped.
    let time: Double?
    let distance: Int
    let fontSize: CGFloat

    var body: some View {
        let isActive = distance == 0
        Group {
            if line.isInterlude {
                InterludeDots(progress: progress(line.start, line.end),
                              time: time ?? 0, active: isActive, size: fontSize * 0.3)
            } else {
                FlowLayout(spacing: fontSize * 0.26, lineSpacing: fontSize * 0.1) {
                    ForEach(Array(line.words.enumerated()), id: \.offset) { _, word in
                        WordView(text: word.text,
                                 progress: isActive ? progress(word.start, word.end) : (distance < 0 ? 1 : 0),
                                 active: isActive,
                                 emphasis: min(1, max(0, (word.end - word.start - 0.25) / 0.9)),
                                 fontSize: fontSize)
                    }
                }
            }
        }
        .font(.system(size: fontSize, weight: .bold, design: .rounded))
        .scaleEffect(isActive ? 1 : 0.92, anchor: .leading)
        .blur(radius: isActive ? 0 : min(Double(abs(distance)), 5) * 1.2)
        .opacity(isActive ? 1 : max(0.35, 1 - Double(abs(distance)) * 0.14))
        .animation(.spring(response: 0.65, dampingFraction: 0.8), value: isActive)
        .animation(.easeOut(duration: 0.6), value: distance)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func progress(_ start: Double, _ end: Double) -> Double {
        guard let time else { return 0 }
        guard end > start else { return time >= start ? 1 : 0 }
        return min(1, max(0, (time - start) / (end - start)))
    }
}

/// One word: fills dim → bright left to right as it's sung, lifts, and (for held words)
/// swells and glows. When its line ends the bright layer fades out smoothly.
private struct WordView: View {
    let text: String
    let progress: Double
    let active: Bool
    /// 0 for quick words, 1 for long held ones.
    let emphasis: Double
    let fontSize: CGFloat

    var body: some View {
        let p = progress
        let swell = active ? sin(.pi * p) : 0
        let lift = active && p > 0 ? 1 - pow(1 - min(1, p * 1.5), 3) : 0
        let feather = 0.4
        let lead = p * (1 + feather)

        Text(text)
            .font(HandFont.font(for: text, size: fontSize * 1.1))
            .foregroundStyle(.white.opacity(0.3))
            .overlay {
                // Glow: unmasked so it isn't clipped to the word's box.
                Text(text)
                    .font(HandFont.font(for: text, size: fontSize * 1.1))
                    .foregroundStyle(.white)
                    .blur(radius: fontSize * 0.22)
                    .opacity(swell * (0.25 + 0.5 * emphasis))
            }
            .overlay {
                Text(text)
                    .font(HandFont.font(for: text, size: fontSize * 1.1))
                    .foregroundStyle(.white)
                    .mask(
                        LinearGradient(stops: [
                            .init(color: .white, location: max(0, lead - feather)),
                            .init(color: .clear, location: min(1, max(0.0001, lead)))
                        ], startPoint: .leading, endPoint: .trailing)
                    )
                    .opacity(active ? 1 : 0)
            }
            .scaleEffect(1 + 0.07 * swell * emphasis, anchor: .bottom)
            .offset(y: -fontSize * 0.07 * lift)
    }
}

private struct InterludeDots: View {
    let progress: Double
    let time: Double
    let active: Bool
    let size: CGFloat

    var body: some View {
        let breathe = active ? 0.08 * sin(time * 3.4) : 0
        HStack(spacing: size * 0.75) {
            ForEach(0..<3, id: \.self) { i in
                let local = min(1, max(0, progress * 3 - Double(i)))
                Circle()
                    .fill(.white)
                    .opacity(active ? 0.25 + 0.75 * local : 0.22)
                    .frame(width: size, height: size)
                    .scaleEffect((active ? 0.75 + 0.35 * local : 0.75) + breathe)
                    .shadow(color: .white.opacity(active ? 0.5 * local : 0), radius: size * 0.6)
            }
        }
        .scaleEffect(active && progress > 0.92 ? 1.15 : 1, anchor: .leading)
        .padding(.vertical, size * 0.6)
    }
}

struct LoadingDots: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: size * 0.75) {
                ForEach(0..<3, id: \.self) { i in
                    let wave = 0.5 + 0.5 * sin(t * 3 - Double(i) * 0.7)
                    Circle()
                        .fill(.white.opacity(0.2 + 0.4 * wave))
                        .frame(width: size, height: size)
                        .scaleEffect(0.75 + 0.3 * wave)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Plain (unsynced)

private struct PlainLyricsView: View {
    let lines: [String]
    let fontSize: CGFloat

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: fontSize * 0.3) {
                Text("Unsynced lyrics")
                    .font(.system(size: fontSize * 0.32, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .textCase(.uppercase)
                    .padding(.bottom, fontSize * 0.3)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line.isEmpty ? " " : line)
                        .font(.system(size: fontSize * 0.62, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(.vertical, fontSize * 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.1),
                                     .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - Transitions

private struct BlurFade: ViewModifier {
    let amount: Double     // 0 = visible
    let rise: CGFloat      // positive: comes from below

    func body(content: Content) -> some View {
        content
            .opacity(1 - amount)
            .blur(radius: 26 * amount)
            .offset(y: rise * amount)
            .scaleEffect(1 - 0.04 * amount, anchor: .leading)
    }
}

extension AnyTransition {
    /// New content rises in out of a blur; old content blurs away upwards.
    static var blurFade: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: BlurFade(amount: 1, rise: 50), identity: BlurFade(amount: 0, rise: 50)),
            removal: .modifier(active: BlurFade(amount: 1, rise: -40), identity: BlurFade(amount: 0, rise: -40))
        )
    }
}

// MARK: - Flow layout

/// Lays words out left to right, wrapping like text, so each word can animate on its own.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    var centered = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let size = arrange(maxWidth: maxWidth, subviews: subviews).1
        return CGSize(width: maxWidth.isFinite ? maxWidth : size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (frames, _) = arrange(maxWidth: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(maxWidth: CGFloat, subviews: Subviews) -> ([CGRect], CGSize) {
        var frames: [CGRect] = []
        var rows: [Range<Int>] = []
        var rowStart = 0
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                rows.append(rowStart..<index)
                rowStart = index
                x = 0
                y += rowHeight + lineSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        rows.append(rowStart..<frames.count)
        if centered && maxWidth.isFinite {
            for row in rows where !row.isEmpty {
                let rowWidth = frames[row.upperBound - 1].maxX - frames[row.lowerBound].minX
                let shift = (maxWidth - rowWidth) / 2
                for i in row { frames[i].origin.x += shift }
            }
        }
        return (frames, CGSize(width: widest, height: y + rowHeight))
    }
}

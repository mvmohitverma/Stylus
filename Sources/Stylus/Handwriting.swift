import AppKit
import CoreText
import SwiftUI

/// Handwritten-looking fonts that ship with macOS: a pen-like italic for Devanagari,
/// Bradley Hand for Latin script.
enum HandFont {
    static func isDevanagari(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0900...0x097F).contains($0.value) }
    }

    static func name(for text: String) -> String {
        isDevanagari(text) ? "ShreeDev0714-BoldItalic" : "BradleyHandITCTT-Bold"
    }

    static func ctFont(for text: String, size: CGFloat) -> CTFont {
        CTFontCreateWithName(name(for: text) as CFString, size, nil)
    }

    static func font(for text: String, size: CGFloat) -> Font {
        Font(ctFont(for: text, size: size))
    }
}

/// A word converted to glyph outlines, in a top-left-origin box.
struct GlyphWord {
    let path: CGPath
    let size: CGSize
    /// Horizontal padding on each side of the ink (room for slanted strokes).
    let pad: CGFloat
}

/// Builds and caches glyph outlines for words (CoreText shapes Devanagari conjuncts correctly).
final class GlyphCache {
    static let shared = GlyphCache()
    private var cache: [String: GlyphWord] = [:]

    func word(_ text: String, size: CGFloat) -> GlyphWord {
        let key = "\(Int(size.rounded()))|\(text)"
        if let cached = cache[key] { return cached }

        let font = HandFont.ctFont(for: text, size: size)
        let attributed = NSAttributedString(string: text,
                                            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let padX = size * 0.14, padY = size * 0.12
        let baseline = padY + ascent

        let path = CGMutablePath()
        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        for run in runs {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            var runFont = font
            if let value = attributes[kCTFontAttributeName as String] {
                runFont = value as! CTFont
            }
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
            for i in 0..<count {
                guard let glyphPath = CTFontCreatePathForGlyph(runFont, glyphs[i], nil) else { continue }
                // Font space is y-up; flip into a y-down box with the baseline at `baseline`.
                let transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1,
                                                  tx: padX + positions[i].x, ty: baseline - positions[i].y)
                path.addPath(glyphPath, transform: transform)
            }
        }

        let word = GlyphWord(path: path,
                             size: CGSize(width: width + padX * 2, height: ascent + descent + padY * 2),
                             pad: padX)
        if cache.count > 4000 { cache.removeAll() }
        cache[key] = word
        return word
    }

    /// Width of a whole line laid out on one row with `spacing` between words.
    func lineWidth(_ words: [String], size: CGFloat, spacing: CGFloat) -> CGFloat {
        guard !words.isEmpty else { return size }
        return words.reduce(0) { $0 + word($1, size: size).size.width } + spacing * CGFloat(words.count - 1)
    }
}

/// One word written in ink: the outline is traced first, then the ink fills in.
struct InkWord: View {
    let text: String
    let size: CGFloat
    /// 0 = not written yet, 1 = fully written.
    let progress: Double
    /// Faint "pencil guide" of not-yet-written text.
    let ghost: Double
    let ink: Color
    let glow: Color

    var body: some View {
        let glyphs = GlyphCache.shared.word(text, size: size)
        let path = Path(glyphs.path)
        let trace = min(1, max(0, progress / 0.7))
        let fill = min(1, max(0, (progress - 0.3) / 0.7))
        let writing = progress > 0 && progress < 1

        ZStack(alignment: .topLeading) {
            if ghost > 0 && progress < 1 {
                path.fill(ink.opacity(ghost * (1 - fill)))
            }
            if progress > 0 {
                path.trim(from: 0, to: trace)
                    .stroke(ink, style: StrokeStyle(lineWidth: max(1, size * 0.03), lineCap: .round, lineJoin: .round))
                path.fill(ink.opacity(fill))
            }
        }
        .frame(width: glyphs.size.width, height: glyphs.size.height, alignment: .topLeading)
        .shadow(color: glow.opacity(progress <= 0 ? 0 : (writing ? 0.9 : 0.45)), radius: size * (writing ? 0.28 : 0.16))
    }
}

enum InkState {
    case ghost, writing, written
}

/// A lyric line written word by word in sync with the song.
struct InkLine: View {
    let line: LyricLine
    let time: Double?
    let state: InkState
    let size: CGFloat
    let ink: Color
    let glow: Color
    var wraps = true
    var centered = true

    var body: some View {
        if line.isInterlude {
            InkDots(progress: state == .written ? 1 : (state == .ghost ? 0 : fraction(line.start, line.end)),
                    breathing: state == .writing ? (time ?? 0) : nil,
                    size: size * 0.22, ink: ink, glow: glow)
        } else if wraps {
            FlowLayout(spacing: size * 0.06, lineSpacing: -size * 0.12, centered: centered) { words }
        } else {
            HStack(spacing: size * 0.06) { words }
        }
    }

    @ViewBuilder private var words: some View {
        ForEach(Array(line.words.enumerated()), id: \.offset) { index, word in
            InkWord(text: word.text, size: size, progress: progress(word),
                    ghost: state == .ghost ? 0.2 : (state == .writing ? 0.1 : 0),
                    ink: ink, glow: glow)
                .rotationEffect(.degrees(Self.jitter(index, line.id) * 2.2))
                .offset(y: CGFloat(Self.jitter(index + 11, line.id)) * size * 0.05)
        }
    }

    private func progress(_ word: LyricWord) -> Double {
        switch state {
        case .ghost: return 0
        case .written: return 1
        case .writing: return fraction(word.start, word.end)
        }
    }

    private func fraction(_ start: Double, _ end: Double) -> Double {
        guard let time else { return 0 }
        guard end > start else { return time >= start ? 1 : 0 }
        return min(1, max(0, (time - start) / (end - start)))
    }

    /// Stable pseudo-random value in -1...1 so each word sits slightly differently, like handwriting.
    static func jitter(_ a: Int, _ b: Int) -> Double {
        let v = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453
        return (v - v.rounded(.down)) * 2 - 1
    }
}

/// Instrumental gap: three ink dots that fill in as the break plays.
struct InkDots: View {
    let progress: Double
    let breathing: Double?
    let size: CGFloat
    let ink: Color
    let glow: Color

    var body: some View {
        let breathe = breathing.map { 0.08 * sin($0 * 3.2) } ?? 0
        HStack(spacing: size * 0.9) {
            ForEach(0..<3, id: \.self) { i in
                let local = min(1, max(0, progress * 3 - Double(i)))
                Circle()
                    .fill(ink.opacity(0.2 + 0.8 * local))
                    .frame(width: size, height: size)
                    .scaleEffect(0.75 + 0.35 * local + breathe)
                    .shadow(color: glow.opacity(0.7 * local), radius: size * 0.8)
            }
        }
        .padding(.vertical, size)
    }
}

/// Lyrics as a page of handwriting: the current line is written in the centre,
/// the previous line fades above it and the next one waits below as a pencil guide.
struct JournalLyrics: View {
    let lines: [LyricLine]
    let time: Double
    let size: CGFloat
    let ink: Color
    let glow: Color
    var centered = true
    var maxWidth: CGFloat = 900

    var body: some View {
        let current = lines.lastIndex { $0.start <= time } ?? -1
        let visible = lines.filter { $0.id >= current - 1 && $0.id <= current + 1 }
        ZStack(alignment: centered ? .center : .leading) {
            ForEach(visible) { line in
                let k = line.id - current
                InkLine(line: line, time: k == 0 ? time : nil,
                        state: k < 0 ? .written : (k == 0 ? .writing : .ghost),
                        size: size, ink: ink, glow: glow, centered: centered)
                    .frame(maxWidth: maxWidth, alignment: centered ? .center : .leading)
                    .rotationEffect(.degrees(InkLine.jitter(line.id, 3) * 1.6))
                    .scaleEffect(k == 0 ? 1 : 0.55, anchor: centered ? .center : .leading)
                    .offset(y: CGFloat(k) * size * (k < 0 ? 1.7 : 1.9))
                    .opacity(k == 0 ? 1 : (k < 0 ? 0.42 : 0.6))
                    .blur(radius: k == 0 ? 0 : 1.2)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .offset(y: size)),
                        removal: .opacity.combined(with: .offset(y: -size * 1.2)).combined(with: .scale(scale: 0.8))))
            }
        }
        .animation(.spring(response: 0.9, dampingFraction: 0.86), value: current)
    }
}

/// Lyrics skywriting: lines sit end to end on a long ribbon across the sky and drift
/// left with the song, so each line passes overhead as it's sung, then dissolves.
struct SkyLyrics: View {
    let lines: [LyricLine]
    let time: Double
    let size: CGFloat
    let ink: Color
    let glow: Color

    var body: some View {
        GeometryReader { geo in
            let spacing = size * 0.06
            let gap = size * 2.2
            let widths = lines.map { line in
                line.isInterlude ? size * 2.5 : GlyphCache.shared.lineWidth(line.words.map(\.text), size: size, spacing: spacing)
            }
            let starts = widths.indices.map { i in widths[..<i].reduce(0) { $0 + $1 + gap } }
            let current = max(0, lines.lastIndex { $0.start <= time } ?? 0)
            let line = lines[current]
            let fraction = line.end > line.start ? min(1, max(0, (time - line.start) / (line.end - line.start))) : 0
            let nextStart = current + 1 < starts.count ? starts[current + 1] : starts[current] + widths[current] + gap
            let scroll = starts[current] + (nextStart - starts[current]) * fraction
            let anchor = geo.size.width * 0.34

            ZStack(alignment: .topLeading) {
                ForEach(lines.filter { $0.id >= current - 2 && $0.id <= current + 2 }) { item in
                    let k = item.id - current
                    let x = anchor + starts[item.id] - scroll
                    let wave = sin(Double(item.id) * 1.7) * Double(size) * 0.9
                    InkLine(line: item, time: k == 0 ? time : nil,
                            state: k < 0 ? .written : (k == 0 ? .writing : .ghost),
                            size: size, ink: ink, glow: glow, wraps: false)
                        .fixedSize()
                        .blur(radius: k < 0 ? CGFloat(-k) * 3 : 0)
                        .opacity(k < 0 ? max(0, 0.7 - Double(-k) * 0.3) : (k == 0 ? 1 : 0.55))
                        .offset(x: x, y: geo.size.height * 0.17 + CGFloat(wave) - (k < 0 ? CGFloat(-k) * size * 0.6 : 0))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }
}

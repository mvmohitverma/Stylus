import Foundation

struct LyricWord: Equatable, Sendable {
    let text: String
    let start: Double
    let end: Double
}

struct LyricLine: Identifiable, Equatable, Sendable {
    let id: Int
    let start: Double
    let end: Double
    let text: String
    let words: [LyricWord]

    var isInterlude: Bool { text.isEmpty }
}

enum LyricsState: Equatable, Sendable {
    case idle
    case loading
    case synced([LyricLine])
    case plain([String])
    case instrumental
    case notFound
    case failed(String)

    /// Which kind of content is shown, for transitions (cheap to compare).
    var kind: Int {
        switch self {
        case .idle: return 0
        case .loading: return 1
        case .synced: return 2
        case .plain: return 3
        case .instrumental: return 4
        case .notFound: return 5
        case .failed: return 6
        }
    }
}

// MARK: - LRCLIB

private struct LRCLibRecord: Decodable {
    let id: Int
    let trackName: String?
    let artistName: String?
    let duration: Double?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?

    var hasSynced: Bool { !(syncedLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasPlain: Bool { !(plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Client for https://lrclib.net — a free, keyless lyrics database.
actor LRCLibClient {
    private var cache: [String: LyricsState] = [:]
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = ["User-Agent": "Stylus/0.1 (macOS now-playing lyrics viewer)"]
        session = URLSession(configuration: config)
    }

    func lyrics(for track: TrackInfo) async -> LyricsState {
        if let cached = cache[track.id] { return cached }
        do {
            var record = try await exactMatch(for: track)
            if record == nil || !(record!.hasSynced || record!.hasPlain || record!.instrumental == true) {
                record = try await searchMatch(for: track) ?? record
            }
            let state = Self.state(from: record, duration: track.duration)
            cache[track.id] = state
            return state
        } catch is CancellationError {
            return .loading
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    /// `/api/get` needs the exact signature (title, artist, album, duration ±2s).
    private func exactMatch(for track: TrackInfo) async throws -> LRCLibRecord? {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        var items = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        if !track.album.isEmpty { items.append(URLQueryItem(name: "album_name", value: track.album)) }
        if track.duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))) }
        components.queryItems = items

        let (data, response) = try await session.data(from: components.url!)
        guard let http = response as? HTTPURLResponse else { return nil }
        if http.statusCode == 404 { return nil }
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(LRCLibRecord.self, from: data)
    }

    /// `/api/search` is fuzzier: try a cleaned-up title and the primary artist.
    private func searchMatch(for track: TrackInfo) async throws -> LRCLibRecord? {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: Self.cleanTitle(track.title)),
            URLQueryItem(name: "artist_name", value: Self.primaryArtist(track.artist))
        ]
        let (data, response) = try await session.data(from: components.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let results = try JSONDecoder().decode([LRCLibRecord].self, from: data)

        func score(_ r: LRCLibRecord) -> Double {
            var s = 0.0
            if r.hasSynced { s += 3 }
            if r.hasPlain { s += 1 }
            if let d = r.duration, track.duration > 0 {
                let diff = abs(d - track.duration)
                s += diff <= 2 ? 3 : (diff <= 6 ? 1.5 : -2)
            }
            return s
        }
        return results
            .filter { $0.hasSynced || $0.hasPlain }
            .max { score($0) < score($1) }
    }

    private static func state(from record: LRCLibRecord?, duration: Double) -> LyricsState {
        guard let record else { return .notFound }
        if record.hasSynced, let synced = record.syncedLyrics {
            let lines = LRCParser.parse(synced, duration: duration)
            if !lines.isEmpty { return .synced(lines) }
        }
        if record.hasPlain, let plain = record.plainLyrics {
            return .plain(plain.components(separatedBy: .newlines))
        }
        if record.instrumental == true { return .instrumental }
        return .notFound
    }

    static func cleanTitle(_ title: String) -> String {
        var t = title
        // "Song - Remastered 2011", "Song - Live at …"
        if let dash = t.range(of: " - ") { t = String(t[..<dash.lowerBound]) }
        // "(feat. X)", "[Live]", "(2019 Remaster)"
        t = t.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? title : t
    }

    static func primaryArtist(_ artist: String) -> String {
        let separators = [", ", " & ", " feat. ", " feat ", " ft. ", " x ", " and "]
        var a = artist
        for sep in separators {
            if let r = a.range(of: sep, options: .caseInsensitive) { a = String(a[..<r.lowerBound]) }
        }
        return a.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - LRC parsing

enum LRCParser {
    /// Parses standard LRC (`[mm:ss.xx]text`), multiple timestamps per line, `[offset:±ms]`,
    /// and enhanced/A2 word timestamps (`<mm:ss.xx>word`). For plain line-level LRC,
    /// word timings are estimated from character counts so the text can be "sung" word by word.
    static func parse(_ text: String, duration: Double) -> [LyricLine] {
        var offset = 0.0
        var entries: [(time: Double, body: String)] = []

        for rawLine in text.components(separatedBy: .newlines) {
            var rest = Substring(rawLine.trimmingCharacters(in: .whitespaces))
            if rest.lowercased().hasPrefix("[offset:"), let close = rest.firstIndex(of: "]") {
                let value = rest[rest.index(rest.startIndex, offsetBy: 8)..<close]
                offset = (Double(value.trimmingCharacters(in: .whitespaces)) ?? 0) / 1000
                continue
            }
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                guard let t = parseTime(tag) else { break }   // metadata tag like [ar:…]
                times.append(t)
                rest = rest[rest.index(after: close)...]
            }
            let body = rest.trimmingCharacters(in: .whitespaces)
            for t in times { entries.append((max(0, t - offset), body)) }
        }

        entries.sort { $0.time < $1.time }
        guard !entries.isEmpty else { return [] }
        // A long intro gets an interlude line so the dots count in to the first lyric.
        if let first = entries.first, first.time > 3, !first.body.isEmpty {
            entries.insert((0, ""), at: 0)
        }

        var lines: [LyricLine] = []
        for (i, entry) in entries.enumerated() {
            let next = i + 1 < entries.count ? entries[i + 1].time : nil
            let end = next ?? (duration > entry.time ? duration : entry.time + 6)
            let (plainText, words) = buildWords(entry.body, start: entry.time, end: end)
            lines.append(LyricLine(id: i, start: entry.time, end: end, text: plainText, words: words))
        }
        return lines
    }

    static func parseTime(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count >= 2, let minutes = Double(parts[0]) else { return nil }
        if parts.count == 2 {
            guard let seconds = Double(parts[1]) else { return nil }
            return minutes * 60 + seconds
        }
        // mm:ss:xx
        guard let seconds = Double(parts[1]), let fraction = Double("0." + parts[2]) else { return nil }
        return minutes * 60 + seconds + fraction
    }

    private static func buildWords(_ body: String, start: Double, end: Double) -> (String, [LyricWord]) {
        if body.contains("<"), let enhanced = enhancedWords(body, start: start, end: end) {
            return (enhanced.map(\.text).joined(separator: " "), enhanced)
        }
        let text = body
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return ("", []) }

        // Estimate how long the line is actually sung: long gaps before the next line
        // shouldn't stretch the words out.
        let weights = tokens.map { Double($0.count) + 1.5 }
        let total = weights.reduce(0, +)
        let available = max(0.3, end - start)
        let span = min(available * 0.92, max(0.9, total * 0.075))

        var words: [LyricWord] = []
        var t = start
        for (token, weight) in zip(tokens, weights) {
            let d = span * weight / total
            words.append(LyricWord(text: token, start: t, end: t + d))
            t += d
        }
        return (tokens.joined(separator: " "), words)
    }

    /// `<00:12.10>Hello <00:12.60>world` → timed words.
    private static func enhancedWords(_ body: String, start: Double, end: Double) -> [LyricWord]? {
        var chunks: [(time: Double, text: String)] = []
        var current = Substring(body)
        var pendingText = ""
        var pendingTime = start
        while let open = current.firstIndex(of: "<") {
            guard let close = current[open...].firstIndex(of: ">"),
                  let t = parseTime(current[current.index(after: open)..<close]) else { return nil }
            pendingText += current[..<open]
            if !pendingText.trimmingCharacters(in: .whitespaces).isEmpty {
                chunks.append((pendingTime, pendingText))
            }
            pendingText = ""
            pendingTime = t
            current = current[current.index(after: close)...]
        }
        pendingText += current
        if !pendingText.trimmingCharacters(in: .whitespaces).isEmpty { chunks.append((pendingTime, pendingText)) }
        guard !chunks.isEmpty else { return nil }

        var words: [LyricWord] = []
        for (i, chunk) in chunks.enumerated() {
            let chunkEnd = i + 1 < chunks.count ? chunks[i + 1].time : min(end, chunk.time + 1.2)
            let tokens = chunk.text.split(whereSeparator: \.isWhitespace).map(String.init)
            guard !tokens.isEmpty else { continue }
            let step = max(0.05, chunkEnd - chunk.time) / Double(tokens.count)
            for (j, token) in tokens.enumerated() {
                let s = chunk.time + Double(j) * step
                words.append(LyricWord(text: token, start: s, end: s + step))
            }
        }
        return words.isEmpty ? nil : words
    }
}

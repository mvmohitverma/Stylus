import SwiftUI

/// The looks Stylus can take. Picked from the floating style bar, keys 1–5, or the Style menu.
enum VisualStyle: String, CaseIterable, Identifiable {
    case cinema, ink, aura, vinyl, clock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cinema: return "Cinema"
        case .ink: return "Ink"
        case .aura: return "Aura"
        case .vinyl: return "Vinyl"
        case .clock: return "Clock"
        }
    }

    var symbol: String {
        switch self {
        case .cinema: return "film"
        case .ink: return "pencil.and.scribble"
        case .aura: return "sparkles"
        case .vinyl: return "record.circle"
        case .clock: return "clock"
        }
    }
}

/// Cinematic scenes, picked automatically from the song (or forced from the style bar).
enum Mood: String, CaseIterable, Identifiable {
    case roadTrip, romance, monsoon, festival, devotion, starryNight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .roadTrip: return "Road trip"
        case .romance: return "Romance"
        case .monsoon: return "Monsoon"
        case .festival: return "Festival"
        case .devotion: return "Devotion"
        case .starryNight: return "Starry night"
        }
    }

    var symbol: String {
        switch self {
        case .roadTrip: return "car.side"
        case .romance: return "heart"
        case .monsoon: return "cloud.rain"
        case .festival: return "party.popper"
        case .devotion: return "flame"
        case .starryNight: return "moon.stars"
        }
    }
}

@MainActor
final class StyleStore: ObservableObject {
    @Published var style: VisualStyle {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: "style"); if ProcessInfo.processInfo.environment["STYLUS_DEBUG"] != nil { print("style ->", style, Thread.callStackSymbols.prefix(8).joined(separator: "\n")) } }
    }
    /// nil = pick the mood automatically from the song.
    @Published var moodOverride: Mood? {
        didSet { UserDefaults.standard.set(moodOverride?.rawValue, forKey: "moodOverride") }
    }

    init() {
        let defaults = UserDefaults.standard
        style = VisualStyle(rawValue: defaults.string(forKey: "style") ?? "") ?? .cinema
        moodOverride = Mood(rawValue: defaults.string(forKey: "moodOverride") ?? "")

        // Command-line overrides (handy for testing): --style vinyl --mood romance
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--style"), i + 1 < args.count, let s = VisualStyle(rawValue: args[i + 1]) {
            style = s
        }
        if let i = args.firstIndex(of: "--mood"), i + 1 < args.count {
            moodOverride = Mood(rawValue: args[i + 1])
        }
    }

    func cycleMood(current: Mood) {
        let all = Mood.allCases
        let index = all.firstIndex(of: moodOverride ?? current) ?? 0
        moodOverride = all[(index + 1) % all.count]
    }
}

/// Guesses a song's mood from its title, album and lyrics (Hindi in Devanagari or
/// Roman script, and English).
enum MoodDetector {
    private static let keywords: [Mood: (strong: [String], weak: [String])] = [
        .roadTrip: (
            ["safar", "musafir", "musafira", "raahi", "rahi", "raste", "rasta", "raston", "manzil", "sadak", "gaadi",
             "road", "roads", "drive", "driving", "highway", "journey", "travel", "ride", "wander", "miles", "mountain",
             "mountains", "pahad", "pahado", "safarnama", "yatra", "awara", "banjara",
             "सफ़र", "सफर", "मुसाफ़िर", "मुसाफिर", "राही", "रास्ते", "रास्ता", "रास्तों", "मंज़िल", "मंजिल", "सड़क",
             "गाड़ी", "पहाड़", "पहाड़ों", "बंजारा", "आवारा", "यात्रा"],
            ["chal", "chalo", "door", "udd", "raah", "चल", "चलो", "दूर", "उड़", "राह"]),
        .romance: (
            ["pyar", "pyaar", "ishq", "mohabbat", "mohabbatein", "prem", "sajna", "sajni", "sanam", "humsafar", "dilbar",
             "love", "lover", "kiss", "darling", "romance", "akhiyaan", "chahat", "jaana", "mehboob",
             "प्यार", "इश्क़", "इश्क", "मोहब्बत", "मोहब्बतें", "प्रेम", "सजना", "सजनी", "सनम", "हमसफ़र", "दिलबर",
             "अखियाँ", "चाहत", "जाना", "महबूब", "आशिक़ी", "आशिकी"],
            ["dil", "jaan", "tum", "baby", "heart", "दिल", "जान", "तुम", "तेरी", "तेरा"]),
        .monsoon: (
            ["barish", "baarish", "sawan", "saawan", "badal", "dard", "tanha", "tanhai", "judaa", "juda", "alvida",
             "aansu", "bewafa", "rain", "tears", "cry", "crying", "sad", "lonely", "goodbye", "broken",
             "बारिश", "सावन", "बादल", "दर्द", "तन्हा", "तन्हाई", "जुदा", "अलविदा", "आँसू", "आंसू", "बेवफ़ा", "बेवफा",
             "ग़म", "गम", "टूटा", "रोना"],
            ["yaad", "alone", "याद", "अकेला"]),
        .festival: (
            ["nach", "naach", "nachle", "dance", "party", "club", "dj", "thumka", "bhangra", "dhol", "jhoom",
             "balle", "shake", "holi", "disco", "groove",
             "नाच", "नाचो", "नचले", "ठुमका", "भांगड़ा", "ढोल", "झूम", "बल्ले", "पार्टी", "होली", "डिस्को"],
            ["beat", "tonight", "floor", "बीट"]),
        .devotion: (
            ["ram", "shyam", "krishna", "kanha", "shiv", "shiva", "shankar", "mahadev", "bhakti", "maula", "khwaja",
             "rab", "khuda", "ganpati", "bappa", "prabhu", "bhagwan", "aarti", "radhe", "hare", "allah", "prayer",
             "राम", "श्याम", "कृष्ण", "कान्हा", "शिव", "शंकर", "महादेव", "भक्ति", "मौला", "ख़्वाजा", "रब", "ख़ुदा",
             "खुदा", "गणपति", "बप्पा", "प्रभु", "भगवान", "आरती", "राधे", "हरे", "ॐ"],
            ["god", "lord", "pray", "maa", "माँ"]),
        .starryNight: (
            ["raat", "chand", "chaand", "taare", "tare", "sitare", "neend", "lori", "khwab", "sapne", "night",
             "moon", "stars", "dream", "dreams", "sleep", "lullaby",
             "रात", "चाँद", "चांद", "तारे", "सितारे", "नींद", "लोरी", "ख़्वाब", "ख्वाब", "सपने", "आसमान"],
            ["sky", "aasman", "आसमां"])
    ]

    static func detect(title: String, album: String, lyrics: [String]) -> Mood {
        var scores: [Mood: Double] = [:]
        func score(_ text: String, weight: Double) {
            for token in tokens(text) {
                for (mood, words) in keywords {
                    if words.strong.contains(where: { matches(token, $0) }) { scores[mood, default: 0] += 2 * weight }
                    else if words.weak.contains(where: { matches(token, $0) }) { scores[mood, default: 0] += 0.5 * weight }
                }
            }
        }
        score(title, weight: 4)
        score(album, weight: 1.5)
        for line in lyrics { score(line, weight: 1) }

        guard let best = scores.max(by: { $0.value < $1.value }), best.value >= 3 else { return .starryNight }
        return best.key
    }

    private static func tokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.letters.union(.nonBaseCharacters).inverted)
            .filter { !$0.isEmpty }
    }

    private static func matches(_ token: String, _ keyword: String) -> Bool {
        token == keyword || (keyword.count >= 4 && token.hasPrefix(keyword))
    }
}

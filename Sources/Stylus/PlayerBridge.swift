import AppKit

enum PlayerApp: String, CaseIterable, Sendable {
    case music
    case spotify

    var bundleID: String {
        switch self {
        case .music: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        }
    }

    var displayName: String {
        switch self {
        case .music: return "Apple Music"
        case .spotify: return "Spotify"
        }
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }
}

struct TrackInfo: Equatable, Hashable, Sendable {
    let id: String
    let title: String
    let artist: String
    let album: String
    /// Seconds.
    let duration: Double
    let source: PlayerApp
}

struct PlayerSnapshot: Sendable {
    let track: TrackInfo
    /// Seconds.
    let position: Double
    let isPlaying: Bool
    let artworkURL: URL?
}

enum PlayerReadResult: Sendable {
    case notRunning
    case stopped
    case active(PlayerSnapshot)
    case notAuthorized(PlayerApp)
    case failed(String)
}

/// Talks to Apple Music and Spotify through AppleScript.
///
/// Every method is synchronous and must be called from a single background queue.
/// Scripts are compiled lazily and only when the player is already running: compiling
/// a `tell` block for an app that isn't installed would make macOS ask "Where is …?".
final class PlayerBridge: @unchecked Sendable {
    private var compiled: [String: NSAppleScript] = [:]

    private static let stateScripts: [PlayerApp: String] = [
        .music: """
        tell application id "com.apple.Music"
            set pState to (player state as text)
            if pState is "stopped" then return {"stopped"}
            set theTrack to current track
            return {pState, (name of theTrack), (artist of theTrack), (album of theTrack), (duration of theTrack), (player position), (persistent ID of theTrack), ""}
        end tell
        """,
        .spotify: """
        tell application id "com.spotify.client"
            set pState to (player state as text)
            if pState is "stopped" then return {"stopped"}
            set theTrack to current track
            return {pState, (name of theTrack), (artist of theTrack), (album of theTrack), ((duration of theTrack) / 1000), (player position), (id of theTrack), (artwork url of theTrack)}
        end tell
        """
    ]

    private static let musicArtworkScript = """
    tell application id "com.apple.Music" to return data of artwork 1 of current track
    """

    func read(_ app: PlayerApp) -> PlayerReadResult {
        guard app.isRunning else { return .notRunning }
        guard let source = Self.stateScripts[app] else { return .notRunning }

        switch run(source, key: app.rawValue) {
        case .failure(let error):
            switch error.code {
            case -1743: return .notAuthorized(app)          // errAEEventNotPermitted
            case -1728, -1719, -1700: return .stopped        // no current track / not a track
            case -600, -609: return .notRunning              // app quit mid-call
            default: return .failed("\(app.displayName): \(error.message)")
            }
        case .success(let list):
            guard list.numberOfItems >= 1 else { return .stopped }
            let state = list.atIndex(1)?.stringValue ?? "stopped"
            if state == "stopped" || list.numberOfItems < 8 { return .stopped }

            let title = list.atIndex(2)?.stringValue ?? ""
            let artist = list.atIndex(3)?.stringValue ?? ""
            let album = list.atIndex(4)?.stringValue ?? ""
            let duration = Self.number(list.atIndex(5))
            let position = Self.number(list.atIndex(6))
            let id = list.atIndex(7)?.stringValue ?? "\(artist)-\(title)"
            var artworkURL: URL?
            if var raw = list.atIndex(8)?.stringValue, !raw.isEmpty {
                // Spotify sometimes returns http:// URLs, which App Transport Security blocks.
                if raw.hasPrefix("http://") { raw = "https://" + raw.dropFirst("http://".count) }
                artworkURL = URL(string: raw)
            }
            guard !title.isEmpty else { return .stopped }

            let track = TrackInfo(id: "\(app.rawValue):\(id)", title: title, artist: artist,
                                  album: album, duration: duration, source: app)
            return .active(PlayerSnapshot(track: track, position: position,
                                          isPlaying: state == "playing", artworkURL: artworkURL))
        }
    }

    /// Raw image bytes of the current Apple Music track's artwork (JPEG/PNG), if any.
    func musicArtworkData() -> Data? {
        guard PlayerApp.music.isRunning else { return nil }
        guard case .success(let descriptor) = run(Self.musicArtworkScript, key: "music-artwork") else { return nil }
        let data = descriptor.data
        return data.isEmpty ? nil : data
    }

    // MARK: - Helpers

    private struct ScriptError: Error {
        let code: Int
        let message: String
    }

    private func run(_ source: String, key: String) -> Result<NSAppleEventDescriptor, ScriptError> {
        let script: NSAppleScript
        if let cached = compiled[key] {
            script = cached
        } else {
            guard let created = NSAppleScript(source: source) else {
                return .failure(ScriptError(code: 0, message: "Could not create script"))
            }
            var compileError: NSDictionary?
            if !created.compileAndReturnError(&compileError) {
                return .failure(Self.scriptError(compileError))
            }
            compiled[key] = created
            script = created
        }

        var error: NSDictionary?
        let result: NSAppleEventDescriptor? = script.executeAndReturnError(&error)
        if let error { return .failure(Self.scriptError(error)) }
        guard let result else { return .failure(ScriptError(code: 0, message: "No result")) }
        return .success(result)
    }

    private static func scriptError(_ info: NSDictionary?) -> ScriptError {
        let code = (info?[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? 0
        let message = info?[NSAppleScript.errorMessage] as? String ?? "AppleScript error \(code)"
        return ScriptError(code: code, message: message)
    }

    private static func number(_ descriptor: NSAppleEventDescriptor?) -> Double {
        guard let descriptor else { return 0 }
        let value = descriptor.doubleValue
        if value != 0 { return value }
        if let text = descriptor.stringValue,
           let parsed = Double(text.replacingOccurrences(of: ",", with: ".")) {
            return parsed
        }
        return 0
    }
}

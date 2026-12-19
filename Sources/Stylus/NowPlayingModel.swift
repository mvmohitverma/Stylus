import AppKit
import SwiftUI

@MainActor
final class NowPlayingModel: ObservableObject {
    @Published private(set) var track: TrackInfo?
    @Published private(set) var isPlaying = false
    @Published private(set) var artwork: NSImage?
    @Published private(set) var artworkVersion = 0
    @Published private(set) var backdrop: CGImage?
    @Published private(set) var palette = ArtworkPalette.fallback
    @Published private(set) var lyrics: LyricsState = .idle
    @Published private(set) var message: String?
    /// Scene picked from the song's title, album and lyrics.
    @Published private(set) var detectedMood: Mood = .starryNight

    /// Position reported by the player at `anchorDate`; we extrapolate between polls
    /// so lyrics animate smoothly at display refresh rate.
    private(set) var anchorPosition: Double = 0
    private(set) var anchorDate = Date()

    private let bridge = PlayerBridge()
    private let scriptQueue = DispatchQueue(label: "stylus.applescript", qos: .userInitiated)
    private let lyricsClient = LRCLibClient()
    private var timer: Timer?
    private var isPolling = false
    private var started = false
    private var lyricsTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    var isDemo: Bool { track?.id == "demo" }

    func start() {
        guard !started else { return }
        started = true

        if CommandLine.arguments.contains("--demo") {
            startDemo()
            return
        }

        poll()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        // Both players broadcast a notification on play/pause/skip: poll immediately.
        let center = DistributedNotificationCenter.default()
        for name in ["com.apple.Music.playerInfo", "com.spotify.client.PlaybackStateChanged"] {
            observers.append(center.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.poll() }
            })
        }
    }

    func position(at date: Date) -> Double {
        guard let track else { return 0 }
        var p = anchorPosition
        if isPlaying { p += date.timeIntervalSince(anchorDate) }
        if track.duration > 0 { p = min(p, track.duration) }
        return max(0, p)
    }

    // MARK: - Polling

    private func poll() {
        guard !isPolling else { return }
        isPolling = true
        let bridge = bridge
        scriptQueue.async {
            let results = PlayerApp.allCases.map { bridge.read($0) }
            let readAt = Date()
            Task { @MainActor [weak self] in
                self?.apply(results, readAt: readAt)
                self?.isPolling = false
            }
        }
    }

    private func apply(_ results: [PlayerReadResult], readAt: Date) {
        var snapshots: [PlayerSnapshot] = []
        var problems: [String] = []
        var anyRunning = false
        for result in results {
            switch result {
            case .active(let s): snapshots.append(s); anyRunning = true
            case .stopped: anyRunning = true
            case .notAuthorized(let app):
                anyRunning = true
                problems.append("Stylus isn't allowed to control \(app.displayName). Enable it in System Settings › Privacy & Security › Automation.")
            case .failed(let text): anyRunning = true; problems.append(text)
            case .notRunning: break
            }
        }

        // Prefer whatever is playing; otherwise stick with the current source to avoid flapping.
        let chosen = snapshots.first(where: \.isPlaying)
            ?? snapshots.first(where: { $0.track.source == track?.source })
            ?? snapshots.first

        guard let snapshot = chosen else {
            if track != nil { clearTrack() }
            message = problems.first ?? (anyRunning
                ? "Nothing is playing"
                : "Open Apple Music or Spotify and play something")
            return
        }
        message = nil

        if snapshot.track.id != track?.id {
            trackChanged(to: snapshot)
            anchorPosition = snapshot.position
            anchorDate = readAt
            isPlaying = snapshot.isPlaying
            return
        }

        // Only re-anchor on real drift (seek, pause) so the extrapolated clock stays smooth.
        let predicted = position(at: readAt)
        if snapshot.isPlaying != isPlaying || abs(predicted - snapshot.position) > 0.4 {
            anchorPosition = snapshot.position
            anchorDate = readAt
        }
        if snapshot.isPlaying != isPlaying { isPlaying = snapshot.isPlaying }
    }

    private func clearTrack() {
        track = nil
        isPlaying = false
        lyrics = .idle
        artwork = nil
        backdrop = nil
        palette = .fallback
        artworkVersion += 1
        lyricsTask?.cancel()
        artworkTask?.cancel()
    }

    private func trackChanged(to snapshot: PlayerSnapshot) {
        let newTrack = snapshot.track
        track = newTrack
        updateMood()

        lyricsTask?.cancel()
        lyrics = .loading
        lyricsTask = Task { [lyricsClient] in
            let state = await lyricsClient.lyrics(for: newTrack)
            guard !Task.isCancelled, self.track?.id == newTrack.id else { return }
            self.lyrics = state
            self.updateMood()
        }

        artworkTask?.cancel()
        artworkTask = Task {
            let image = await loadArtwork(for: snapshot)
            guard !Task.isCancelled, self.track?.id == newTrack.id else { return }
            nonisolated(unsafe) let source = image
            let (palette, backdrop) = await Task.detached(priority: .userInitiated) {
                guard let source else { return (ArtworkPalette.fallback, CGImage?.none) }
                return (PaletteExtractor.extract(from: source), ArtworkLoader.backdrop(from: source))
            }.value
            guard !Task.isCancelled, self.track?.id == newTrack.id else { return }
            self.artwork = image
            self.backdrop = backdrop
            self.palette = palette
            self.artworkVersion += 1
        }
    }

    private func updateMood() {
        guard let track else { return }
        var lines: [String] = []
        switch lyrics {
        case .synced(let synced): lines = synced.map(\.text)
        case .plain(let plain): lines = plain
        default: break
        }
        let mood = MoodDetector.detect(title: track.title, album: track.album, lyrics: lines)
        if mood != detectedMood { detectedMood = mood }
    }

    private func loadArtwork(for snapshot: PlayerSnapshot) async -> NSImage? {
        if snapshot.track.source == .music {
            let bridge = bridge
            let data: Data? = await withCheckedContinuation { continuation in
                scriptQueue.async { continuation.resume(returning: bridge.musicArtworkData()) }
            }
            if let data, let image = NSImage(data: data) { return image }
        }
        if let url = snapshot.artworkURL, let data = await ArtworkLoader.download(url),
           let image = NSImage(data: data) {
            return image
        }
        if let url = await ArtworkLoader.itunesArtworkURL(for: snapshot.track),
           let data = await ArtworkLoader.download(url) {
            return NSImage(data: data)
        }
        return nil
    }

    // MARK: - Demo mode (no player needed)

    private func startDemo() {
        let demo = TrackInfo(id: "demo", title: "Paper Lanterns", artist: "The Night Shift",
                             album: "Stylus Demo", duration: 58, source: .music)
        track = demo
        isPlaying = true
        anchorPosition = 0
        anchorDate = Date()
        lyrics = .synced(LRCParser.parse(Self.demoLRC, duration: demo.duration))
        updateMood()
        let image = ArtworkLoader.demoArtwork()
        artwork = image
        backdrop = ArtworkLoader.backdrop(from: image)
        palette = PaletteExtractor.extract(from: image)
        artworkVersion += 1
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.position(at: Date()) >= demo.duration - 0.01 {
                    self.anchorPosition = 0
                    self.anchorDate = Date()
                }
            }
        }
    }

    private static let demoLRC = """
    [ti:Paper Lanterns]
    [ar:The Night Shift]
    [00:00.50]
    [00:03.00]Streetlights hum a quiet tune
    [00:07.00]Paper lanterns chase the moon
    [00:11.00]Every word we never said
    [00:15.00]Drifting softly overhead
    [00:19.00]
    [00:23.00]Drop the needle, let it spin
    [00:27.00]Every ending folds back in
    [00:31.00]Hold the light and hold it near
    [00:35.00]All the colours land right here
    [00:39.50]
    [00:43.00]Streetlights hum a quiet tune
    [00:47.00]We'll be dancing on the moon
    [00:51.00]Oh, we'll be dancing on the moon
    """
}

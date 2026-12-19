import AppKit
import SwiftUI

@main
struct StylusApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = NowPlayingModel()
    @StateObject private var store = StyleStore()

    var body: some Scene {
        WindowGroup("Stylus") {
            ContentView(model: model, store: store)
                .onAppear { model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1440, height: 900)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Style") {
                ForEach(Array(VisualStyle.allCases.enumerated()), id: \.element) { index, style in
                    Button(style.title) { withAnimation(.easeInOut(duration: 0.9)) { store.style = style } }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
                Button("Next Mood Scene") { store.cycleMood(current: model.detectedMood) }
                    .keyboardShortcut("]", modifiers: .command)
                Button("Pick Mood Automatically") { store.moodOverride = nil }
                    .keyboardShortcut("0", modifiers: .command)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { DebugShots.runIfRequested() }
        // Needed when launched as a bare executable (swift run / Xcode) rather than a .app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // A now-playing screen shouldn't let the display go to sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .userInitiated],
            reason: "Showing now playing and lyrics")

        let windowed = CommandLine.arguments.contains("--windowed")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            guard let window = NSApp.windows.first else { return }
            window.backgroundColor = .black
            window.collectionBehavior.insert(.fullScreenPrimary)
            if !windowed && !window.styleMask.contains(.fullScreen) {
                window.toggleFullScreen(nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

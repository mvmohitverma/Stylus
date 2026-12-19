# Stylus

A full-screen now-playing display for macOS. Stylus reads the current track from Apple Music or
Spotify and turns it into a live scene with time-synced lyrics, album-art colours and a large clock.

Built with SwiftUI and SpriteKit. No third-party packages, no account, no API keys.

![Cinema style, romance scene](docs/cinema-romance.jpg)

| Road trip | Monsoon |
| --- | --- |
| ![Cinema style, road trip scene](docs/cinema-road-trip.jpg) | ![Cinema style, monsoon scene](docs/cinema-monsoon.jpg) |

| Ink | Vinyl |
| --- | --- |
| ![Ink style](docs/ink.jpg) | ![Vinyl style](docs/vinyl.jpg) |

| Aura | Clock |
| --- | --- |
| ![Aura style](docs/screenshot.png) | ![Clock style](docs/clock.jpg) |

## Features

- **Synced lyrics** from [LRCLIB](https://lrclib.net), animated word by word. When a song has only
  line timing, word timing is estimated.
- **Five styles**: Cinema, Ink (handwritten lyrics), Aura, Vinyl (a turntable) and Clock.
- **Six mood scenes**: road trip, romance, monsoon, festival, devotion and starry night. The mood is
  picked from keywords in the title, album and lyrics, or you can choose it yourself.
- **Colours from the artwork**, used for the background and glow.
- **Demo mode**, so you can try it without a music player.

## Requirements

- macOS 15 or later
- Xcode 16 or later (Swift 6 toolchain)
- The Apple Music or Spotify desktop app (not needed for demo mode)

## Build and run

Run these from the project folder.

```bash
./build-app.sh
open build/Stylus.app
```

To try it with the built-in track and lyrics:

```bash
open build/Stylus.app --args --demo
```

**In Xcode:** open `Package.swift`, pick the `Stylus` scheme and "My Mac", then press ⌘R.

The first time Stylus reads a player, macOS asks for permission to control Apple Music or Spotify.
Click **OK**. If you declined, turn it on in System Settings › Privacy & Security › Automation.

## Shortcuts

| Keys | Action |
| --- | --- |
| ⌘1 – ⌘5 | Switch style |
| ⌘] | Next mood scene |
| ⌘0 | Pick the mood automatically |
| ⌃⌘F | Enter or leave full screen |

## Launch flags

| Flag | Effect |
| --- | --- |
| `--demo` | Built-in track and lyrics, no player needed |
| `--windowed` | Don't go full screen on launch |
| `--style <name>` | `cinema`, `ink`, `aura`, `vinyl` or `clock` |
| `--mood <name>` | `roadTrip`, `romance`, `monsoon`, `festival`, `devotion` or `starryNight` |

## Privacy

Stylus has no analytics and no server of its own. To find lyrics it sends the track's title, artist,
album and duration to LRCLIB. If the player provides no artwork, it sends the artist and title to
Apple's iTunes Search API. Spotify artwork is downloaded from the URL Spotify provides.

## How it works

| File | What it does |
| --- | --- |
| `PlayerBridge.swift` | Reads the player's state through AppleScript |
| `NowPlayingModel.swift` | Tracks the current song and playback position; holds the demo track |
| `Lyrics.swift` | LRCLIB client and LRC parser |
| `Artwork.swift` | Artwork loading and palette extraction |
| `LyricsView.swift`, `Handwriting.swift` | Lyric animation |
| `Styles.swift`, `StyleViews.swift` | Styles, mood detection and the style picker |
| `MoodScenes.swift`, `SceneTextures.swift` | Animated mood scenes and their generated textures |

## Credits

- Inspired by **Needle**. Stylus is an independent, original implementation with its own code, name
  and visuals. It is not affiliated with or endorsed by Needle.
- Lyrics come from [LRCLIB](https://lrclib.net). Lyrics and artwork belong to their respective owners
  and are not covered by this project's licence.
- Apple Music and Spotify are trademarks of their owners. Stylus is not affiliated with either.

Made by Mohit Verma, founder of The Techgram.

## License

[MIT](LICENSE)

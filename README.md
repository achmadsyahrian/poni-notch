<div align="center">

# Poni

**A Dynamic Island–style companion that lives in your MacBook's notch.**
Built from scratch in SwiftUI. Lightweight, private, and made for everyday dev work.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![License: MIT](https://img.shields.io/badge/License-MIT-D7F25C)

<img src="docs/preview/hero.jpg" alt="Poni showing Now Playing with synced lyrics" width="860">

</div>

Hover over the notch and Poni grows out of it with a spring animation: music controls with live lyrics,
today's calendar, a file shelf, clipboard history, and a small hub for Claude Code. Move the mouse away and
it folds back into the notch. When something happens (charger plugged in, earbuds connected, Claude asking
for permission) it briefly expands to tell you.

The name comes from *poni*, Indonesian for "bangs": the notch looks like a fringe of hair at the top of the screen.

> Available in English and Indonesian. Poni follows your macOS language, or you can pick one in Settings.

## Features

### Now Playing, from any app or browser tab
Spotify, Apple Music, or a YouTube video in Brave: Poni reads the system's Now Playing session, so it isn't
tied to one app. Scrub, skip, play and pause. The waveform takes its color from the album art.

**Synced lyrics** are fetched from [LRCLIB](https://lrclib.net) and scroll karaoke-style, line by line.
They can also run as a single line under the closed notch.

<img src="docs/preview/closed-lyrics.jpg" alt="Lyrics under the closed notch" width="640">

### Three styles, light and dark
Pick a style in Settings. Each one follows the system appearance and has its own motion character:
**Onyx** blends into the notch like a Dynamic Island, **Glass** fades from black into a frosted panel,
and **Poni** has a scalloped fringe, a lime accent, and the bounciest springs.

| Glass | Poni | Onyx (light) |
|:-:|:-:|:-:|
| <img src="docs/preview/media-glass.jpg" alt="Glass style"> | <img src="docs/preview/media-poni.jpg" alt="Poni style"> | <img src="docs/preview/media-onyx-light.jpg" alt="Onyx style in light mode"> |

### Calendar and system status
A large clock (with a typeface that changes per style), today's next events from the Calendar app, plus RAM
and battery meters. RAM turns orange, then red, as memory fills up.

<img src="docs/preview/calendar.jpg" alt="Calendar tab" width="860">

### File Shelf
Drag files from Finder onto the notch to park them, then drag them out again into any app. Only references
are stored, never copies.

<img src="docs/preview/shelf.jpg" alt="File Shelf tab" width="860">

### Clipboard history
Searchable history of copied text, links, and images, with up to three pinned items. History stays in memory
only, and anything a password manager marks as concealed is never recorded.

<img src="docs/preview/clipboard.jpg" alt="Clipboard tab" width="860">

### Claude Code companion
- **Session status**: see which Claude Code sessions are working, waiting, finished, or asking for permission,
  with a notch alert when one needs you.
- **Quick Ask**: a one-shot question box backed by your local `claude` CLI, using Haiku by default or Sonnet
  when you need more. It runs without tools, plugins, or MCP servers and sends only the last exchange as
  context, so it stays fast and light on usage.
- **Project launcher**: open favorite project folders in VS Code with one click.
- **MySQL switch**: stop and restart a local DBngin MySQL server to free memory when you're not coding.

<img src="docs/preview/claude.jpg" alt="Claude tab" width="860">

### Live notifications
Short alerts that grow out of the notch for charging, volume, brightness, Bluetooth devices, and Claude Code.

<img src="docs/preview/notice-charge.jpg" alt="Charging notification" width="420"> <img src="docs/preview/notice-bluetooth.jpg" alt="Bluetooth notification" width="420">
<img src="docs/preview/notice-volume.jpg" alt="Volume notification" width="420"> <img src="docs/preview/notice-claude.jpg" alt="Claude permission notification" width="420">

### Settings
Style, language, appearance, lyrics mode, clipboard size, per-type alerts, and launch at login.

<img src="docs/preview/settings.jpg" alt="Settings tab" width="860">

## Requirements

- A MacBook with a notch, on macOS 14 Sonoma or later (Apple silicon)
- Xcode Command Line Tools (`xcode-select --install`). The full Xcode app is not needed.
- Optional: [Claude Code](https://claude.com/claude-code) for the Claude tab, VS Code for the launcher,
  [DBngin](https://dbngin.com) for the MySQL switch

## Download

Grab `Poni-x.y.z.zip` from the [latest release](https://github.com/achmadsyahrian/poni-notch/releases/latest),
unzip it, and move **Poni.app** to Applications. Poni isn't notarized, so the first time macOS blocks it:
open it once, then click **Open Anyway** in **System Settings → Privacy & Security**.

## Build and install

```bash
git clone https://github.com/achmadsyahrian/poni-notch.git
cd poni-notch
./scripts/build.sh --install
```

This builds `Poni.app`, copies it to `/Applications`, and launches it. Poni has no Dock icon. It registers
itself to open at login on first launch (you can turn this off in Settings), and you quit it from
**Settings → Quit Poni**.

`./scripts/build.sh` without `--install` only produces `build/Poni.app`.

On first use macOS asks for **Calendar** access (calendar tab) and **Bluetooth** access (device alerts).

## Claude Code integration (optional)

Session status comes from [Claude Code hooks](https://docs.claude.com/en/docs/claude-code/hooks).
Poni installs a small script at `~/Library/Application Support/app.poni.Poni/poni-hook.sh` that writes each
event to a local folder Poni watches. It makes no network calls and never blocks Claude.

Add this to `~/.claude/settings.json` (merge it with any hooks you already have):

<details>
<summary>Hook configuration</summary>

```json
{
  "hooks": {
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" working; exit 0" }] }],
    "PreToolUse":       [{ "matcher": "*", "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" working; exit 0" }] }],
    "PostToolUse":      [{ "matcher": "*", "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" working; exit 0" }] }],
    "Notification":     [{ "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" notify; exit 0" }] }],
    "Stop":             [{ "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" done; exit 0" }] }],
    "SessionEnd":       [{ "hooks": [{ "type": "command", "timeout": 5, "command": "f=\"$HOME/Library/Application Support/app.poni.Poni/poni-hook.sh\"; [ -x \"$f\" ] && \"$f\" end; exit 0" }] }]
  }
}
```

</details>

To remove the integration, delete the entries that mention `poni-hook.sh`.

## How it works

| Piece | Approach |
|---|---|
| Notch window | A borderless, non-activating `NSPanel` above the menu bar. Mouse events pass through except over the panel's current shape. |
| Animation | SwiftUI springs. The panel shape (concave "ears" and rounded bottom) is an animatable `Shape`. Tab switches use a faster spring and a light transition so they stay smooth. |
| Now Playing | [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter), run through `/usr/bin/perl`, because since macOS 15.4 only Apple-signed processes may read the MediaRemote framework. |
| Lyrics | LRCLIB API, cached on disk, with titles cleaned of "(Official Video)" and similar before searching. |
| Waveform | Core Animation layers, so the animation runs in the render server instead of the app. |
| Calendar | EventKit |
| Volume | CoreAudio property listeners on the default output device |
| Brightness | The private DisplayServices framework (there is no public API), polled lightly. Gradual auto-brightness changes are ignored. |
| Bluetooth | IOBluetooth for audio devices, IOKit HID notifications for mice and keyboards (including BLE) |
| Claude Quick Ask | `claude -p` with no tools, no setting sources, and a short system prompt |

Typical footprint is about 45–55 MB of RAM. CPU is near zero when idle and a few percent while the
waveform animates.

## Privacy

- **Lyrics**: the track title, artist, album, and duration are sent to LRCLIB. Turn lyrics off in Settings
  to stop this.
- **Quick Ask**: questions go through your own Claude Code CLI and account.
- Everything else (clipboard, shelf, calendar, sessions, device status) stays on your Mac.

## Project layout

```
Sources/Poni/       App code (SwiftUI + AppKit), one file per feature
Resources/          Info.plist and the Claude Code hook script
Vendor/             mediaremote-adapter (BSD 3-Clause)
scripts/build.sh    Builds and bundles Poni.app without Xcode
scripts/release.sh  Tags a version and publishes a GitHub release (see CHANGELOG.md)
docs/preview/       README images
```

### Regenerating the previews

The README images are rendered by the app itself from fictional sample data, so they never contain personal
information:

```bash
swift run Poni --render-previews docs/preview
```

A quick self-check for the lyrics parser and other pure logic:

```bash
swift run Poni --selftest
```

## Credits

- [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg (BSD 3-Clause)
- [LRCLIB](https://lrclib.net) for the free lyrics database
- SF Pro and SF Symbols by Apple

## License

[MIT](LICENSE) © Achmad Syahrian

# Top Notch

A native, Dynamic Island–style notch app for MacBooks with a notch (built and tested on a MacBook Air M2).
It sits over the notch, shows live activities beside it, pops out short notifications,
and opens into a panel when you hover over it.

> 🇹🇷 Türkçe arayüz desteklenir; sistem dili Türkçe ise uygulama otomatik olarak Türkçe açılır.

## Features

| | |
|---|---|
| **Now Playing** | Spotify and Apple Music: artwork, title, artist, progress (click to seek), play/pause/next/previous, equalizer tinted with the artwork color, "new song" pop-out |
| **Volume & brightness HUD** | Pops out of the notch when you change volume or display brightness |
| **Battery** | Charger plugged/unplugged animation, low-battery warning, level in the header |
| **Timer** | 1/5/10/25 min presets, pause / +1 min / stop, countdown beside the notch, chime when done; survives restarts |
| **Calendar** | Next events of the day, "starts in 5 min" alert, one-click **Join** for Google Meet / Zoom / Teams / FaceTime / Webex links |
| **File shelf** | Drag files onto the notch to park them; drag them back out, open, reveal in Finder or AirDrop |
| **Calls** | FaceTime, WhatsApp, Zoom, Teams, Discord, Slack, Telegram and Google Meet / Teams / Zoom in the browser: live indicator, call timer, system-wide microphone mute, jump to the call app |
| **Privacy indicator** | Orange/green dot when the microphone or camera is in use |
| **Two activities at once** | Like iPhone: the second activity appears as a small bubble next to the island |

## Install

1. Download `TopNotch-<version>.dmg` and open it.
2. Drag **Top Notch** onto the **Applications** folder.
3. Open it from Applications. The setup assistant asks for the language (Türkçe / English),
   what the island shows, how it behaves, whether it opens at login, and calendar access.
   You can run it again from the menu bar icon → *Setup Assistant…*

> **First launch:** the app is not notarized by Apple, so macOS blocks it the first time.
> Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to
> "Top Notch", then confirm. This is needed only once.
> (Terminal alternative: `xattr -dr com.apple.quarantine "/Applications/Top Notch.app"`.)

## Build & run (no Xcode needed)

Requires macOS 14+ and the Xcode Command Line Tools (`xcode-select --install`).

```bash
scripts/build_app.sh             # -> build/TopNotch.app
open build/TopNotch.app
scripts/build_app.sh --install   # optional: copy to /Applications (needed for "Launch at login")
scripts/make_dmg.sh              # -> build/TopNotch-<version>.dmg, ready to share
scripts/make_assets.sh           # regenerate the app icon and the DMG background
swift run IslandCoreChecks       # unit checks for the pure logic
```

Settings live in the menu bar icon (capsule) or the gear in the open island:

| Page | What you decide |
|---|---|
| General | open on hover + delay, haptics, **stay fixed when switching desktops**, launch at login, reset |
| What it shows | each feature on/off, volume and brightness HUD separately, second-activity bubble |
| Notifications | which pop-outs appear (new song, charger, low battery + level, meeting soon + lead time, call started, timer sound) |
| What it controls | playback, seek, microphone mute, opening apps, joining meetings, AirDrop — when off, the island only shows the information |
| Apps | read Spotify / Apple Music; detect calls from call apps and/or browser tabs |

The island lives in a private Space above every desktop, so it stays perfectly still while you switch
desktops with Ctrl + ←/→ or a swipe (it can be turned off under General).

### Permissions

| Permission | Why | When it is asked |
|---|---|---|
| Automation → Spotify / Music | read and control playback | first time a player is running |
| Automation → your browser | detect a Google Meet / Teams / Zoom web call | first call while the browser is open |
| Calendars | upcoming events | first launch |
| Screen Recording (optional) | nothing required today; reserved for window-title detection | only from Settings |

No microphone or camera permission is needed: the app only reads *whether* they are in use.

**Tip:** an ad-hoc signed build gets a new identity each rebuild, so macOS may ask again.
Create a self-signed code-signing certificate named `TopNotch Dev` in Keychain Access
(Certificate Assistant → Create a Certificate → Code Signing) and the build script will use it automatically.

## Known limitations

- **Incoming calls** (who is calling + answer button) cannot be detected: macOS does not expose other apps' notifications. Active calls are detected from microphone/camera use plus the call app or browser tab.
- **Now Playing** covers Spotify and Apple Music. Browser media (YouTube etc.) needs the private MediaRemote API, which macOS 15.4+ closed to third-party apps; a `mediaremote-adapter` based bridge is planned.
- The system volume/brightness HUD is still shown alongside the island's own.
- With Command Line Tools only, SwiftUI's `@State` and the XCTest/Swift Testing macros are unavailable (their compiler plugins ship with Xcode); the code uses `@StateObject` + `ViewState`, and `IslandCoreChecks` instead of a test target.

## Project layout

```
Sources/
  IslandCore/          pure logic (meeting-link parser, formatting, activity priority)
  IslandCoreChecks/    unit checks:  swift run IslandCoreChecks
  TopNotch/
    App/               entry point, app delegate, menu bar item, settings window
    Core/              AppEnvironment (activity manager + layout), IslandState, Prefs, ScriptRunner
    Window/            NotchPanel + pointer tracking over the notch
    UI/                island shape, compact / peek / expanded views, shared components
    Features/          NowPlaying, HUD, Battery, Timer, Calendar, Shelf, Calls
    Settings/          SettingsView
Resources/             Info.plist, en.lproj, tr.lproj
scripts/build_app.sh
```

Adding a feature: write a service in `Features/<Name>/`, own it in `AppEnvironment`, add an `ActivityKind`
if it needs a live activity, and a card in `HomeTab`.

### Design checks without Screen Recording

`TN_SNAPSHOT=/tmp/island.png build/TopNotch.app/Contents/MacOS/TopNotch` opens the island,
saves a picture of it and quits. Add `TN_ONBOARDING=1 TN_ONBOARDING_STEP=0…4` to capture a page of
the setup assistant instead, or `TN_SNAPSHOT_CLOSED=1` to capture the closed island.

## License

Copyright © 2026 Fatih Saygın

Top Notch is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License as published by the Free Software Foundation, either version 3 of the
License, or (at your option) any later version. It is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See [LICENSE](LICENSE) for the full text.

Top Notch is an independent project and is not affiliated with or endorsed by Apple Inc.
Dynamic Island, MacBook, FaceTime and Apple Music are trademarks of Apple Inc.

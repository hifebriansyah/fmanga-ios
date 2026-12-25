# fmanga for iOS

The native iPhone and iPad app of [fmanga](https://github.com/hifebriansyah/fmanga-web) (project `../fmanga-web`; the Android app is
`../fmanga-android`): browse manga, have the server download chapters, and read them. Swift and SwiftUI, no WebView; iOS 17 and later. The server
needs no change for it.

## What it does

- **List, Today and Week**. Today is the first ten of the hot list and Week the next ten, like the Android app.
- **Search** in the usual sources, or in one you choose.
- **A manga**: its chapters and the state of each one. Download one chapter, all missing ones or only the latest, refresh the chapters, turn the
  order around, add it to or remove it from the list.
- **Reader**: tap or swipe for the next page, tap the page number for the title and the chapter buttons, pinch to zoom. Long strips scroll
  down. After the last page comes the next chapter.
- **Downloads**: what is queued and running.

## Server address

It starts with `mf-asus.local:3001`. Change it in the settings. Without a port, 3001 is used. iOS asks once whether fmanga may use the local network;
without that it finds nothing (Settings › Privacy & Security › Local Network).

There is no login and the connection is plain HTTP, like the web page: use it on a trusted network only.

## Build

Needs Xcode 16 or later with an iOS simulator runtime. Open `Fmanga.xcodeproj` and press Run, or:

```bash
xcodebuild -project Fmanga.xcodeproj -scheme Fmanga -destination 'platform=iOS Simulator,name=iPhone 16' test
```

For a real iPhone, choose your team in Xcode under Signing & Capabilities. No other packages are needed. The folders are synchronized: a new file
in them is part of the app without a change to the project file.

To try it without touching the real list and chapters, run a copy of the server on this computer: change `DATA_DIR` in the copy's `src/main.rs`, start
it with `FMANGA_PORT=3901`, and give the app in the simulator the address `127.0.0.1:3901`.

## Files

| File | What it is |
|---|---|
| `Fmanga/Manga.swift` | A manga, its chapters and downloads, as the server sends them |
| `Fmanga/Api.swift` | The server's API |
| `Fmanga/Server.swift` | The server's address |
| `Fmanga/Pictures.swift` | Loading and keeping covers and pages |
| `Fmanga/UI/` | The lists, search, a manga, downloads, the reader, colours |
| `tools/make_icons.py` | Writes `Assets.xcassets`: the icons ([Lucide](https://lucide.dev), ISC License), the logo and the app icon (needs Pillow) |

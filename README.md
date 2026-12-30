# Audiamp for iOS

Offline-first music and audiobook player built with SwiftUI, AVFoundation and MediaPlayer.

## Current features

- Local multi-file import from the Files app (MP3, M4A, M4B, AAC, WAV, AIFF and CAF)
- Unified music and audiobook library with metadata, embedded artwork, search, filters and favorites
- Persistent queue with previous, next, shuffle and repeat modes
- Audiobook resume positions, playback speed, configurable skip interval and bookmarks
- Sleep timer, background audio and lock-screen/headset controls
- Dark, high-contrast Audiamp interface inspired by enthusiast audio players
- Automatic migration from the original audiobook-only catalog

## Install and update with Feather

Add this source once in [Feather](https://github.com/claration/Feather) under Sources:

```text
https://github.com/vinidyoxes/audiamp-ios/releases/latest/download/feather.json
```

Each successful build of the latest commit pushed to `main` publishes an unsigned IPA
and updates the source. Refresh Sources, select Audiamp, then sign and install it.
Keep the same signing team and bundle identifier and install over the existing app
to retain local files. Avoid uninstalling Audiamp before updating.

You can also download the IPA directly from [Releases](https://github.com/vinidyoxes/audiamp-ios/releases/latest).

## Generate the Xcode project

The repository uses [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
xcodegen generate
open Audiamp.xcodeproj
```

The iOS target currently supports iOS 16 and newer. Building requires macOS with Xcode.

## Product direction

The visual language is intentionally original to Audiamp. It borrows dense transport controls,
high contrast and customization cues from advanced players without copying third-party branding
or proprietary assets.

# Audiamp — iOS audiobook player

## Goal
Offline-first native iOS audiobook player with Google Drive as an optional cloud library and streaming source. Target installation via Sideloadly on Windows after macOS CI build.

## Stack
- SwiftUI: library, book details, player, settings
- AVFoundation: playback of supported codecs and remote media
- MediaPlayer / MPNowPlayingInfoCenter: lock-screen and headset controls
- Google OAuth + Drive API: user-authorized library access
- Local app storage: imported files, optional downloads, cached playback segments, progress

## MVP scope
1. Import MP3/M4A files from Files and play with background audio.
2. Precise seek, configurable skip intervals, playback speed, sleep timer, bookmarks, and resume positions.
3. Treat a folder of ordered audio tracks as one book; support a single long audio file as one book.
4. Add Google Drive OAuth, folder selection, browsing, partial HTTP retrieval and bounded cache for streaming.
5. Sync playback progress across devices only after explicit user authorization to write app metadata to Drive.

## Constraints
- Build requires Xcode on macOS; Windows can edit source and use Sideloadly to install a properly packaged IPA.
- GitHub Actions macOS runners can compile, but generating a sideloadable IPA may require additional packaging/signing steps. A successful build alone does not guarantee a usable IPA.
- Use the narrowest practical Drive OAuth scope; access to an arbitrary existing folder may require broader authorization than drive.file.
- Streaming, codec support and background playback require on-device validation.
- Do not commit credentials, OAuth client secrets, or user audio files.

## Proposed folders
`Audiamp/App`, `Audiamp/Models`, `Audiamp/Views`, `Audiamp/Playback`, `Audiamp/Drive`, `Audiamp/Persistence`, `Audiamp/Resources`, `.github/workflows`.

## Implemented foundation
- Unified `MediaItem` catalog for music and audiobooks, including v1 catalog migration.
- Multi-file local import with embedded title, artist, album and duration metadata.
- Persistent favorites, listening history, progress and bookmarks.
- Queue navigation, shuffle, repeat, sleep timer and media-center remote commands.
- Custom SwiftUI library, mini player, Now Playing and settings surfaces.

## Next milestone
Compile on a macOS runner and validate playback, background controls, metadata extraction and the
document picker on a physical iPhone. After that, add embedded artwork persistence and decide whether
the audio engine should move from `AVPlayer` to `AVAudioEngine` for a real multi-band equalizer.

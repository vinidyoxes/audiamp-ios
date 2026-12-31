import AVFoundation
import Combine
import Foundation
import MediaPlayer

struct PlaybackSource: Identifiable, Equatable {
    let id: String
    let url: URL
    let title: String
    let artist: String
    let album: String
    let kind: MediaKind
    var artworkURL: URL?
}

enum RepeatMode: String, CaseIterable {
    case off
    case all
    case one

    var icon: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .off: return "Repetição desativada"
        case .all: return "Repetir fila"
        case .one: return "Repetir faixa"
        }
    }
}

@MainActor
final class AudioPlayer: ObservableObject {
    @Published var title = "Nada reproduzindo"
    @Published var artist = ""
    @Published var album = ""
    @Published var kind: MediaKind = .audiobook
    @Published var artworkURL: URL?
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var speed: Float = 1
    @Published var currentItemID: String?
    @Published private(set) var queue: [PlaybackSource] = []
    @Published var isShuffling = false
    @Published var repeatMode: RepeatMode = .off
    @Published private(set) var bookmarks: [Double] = []
    @Published private(set) var sleepTimerEnd: Date?
    @Published private(set) var sleepTimerRemaining: TimeInterval = 0

    private var player: AVPlayer?
    private var pendingSeek: UUID?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var resumeWork: DispatchWorkItem?
    private var sleepTimer: Timer?
    private var audiobookSpeed: Float = 1

    init() {
        configureRemoteCommands()
        configureAudioSession()
    }

    func load(
        _ source: PlaybackSource,
        queue newQueue: [PlaybackSource],
        autoplay: Bool = true,
        resume: Bool? = nil
    ) {
        saveProgress()
        queue = newQueue.isEmpty ? [source] : newQueue
        prepare(source, autoplay: autoplay, resume: resume ?? (source.kind == .audiobook))
    }

    func updateArtwork(for id: String, url: URL?) {
        if let index = queue.firstIndex(where: { $0.id == id }) {
            queue[index].artworkURL = url
        }
        if currentItemID == id { artworkURL = url }
    }

    func playQueueItem(id: String) {
        guard let source = queue.first(where: { $0.id == id }) else { return }
        prepare(source, autoplay: true, resume: source.kind == .audiobook)
    }

    private func prepare(_ source: PlaybackSource, autoplay: Bool, resume: Bool) {
        saveProgress()
        tearDownCurrentPlayer(save: false)
        duration = 0
        currentItemID = source.id
        title = source.title
        artist = source.artist
        album = source.album
        kind = source.kind
        artworkURL = source.artworkURL
        speed = source.kind == .audiobook ? audiobookSpeed : 1
        bookmarks = loadBookmarks(for: source.id)

        let item = AVPlayerItem(url: source.url)
        let newPlayer = AVPlayer(playerItem: item)
        player = newPlayer
        timeObserver = newPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self, weak newPlayer] _ in
            guard let self, let newPlayer else { return }
            Task { @MainActor in
                guard self.player === newPlayer else { return }
                // A periodic callback may have been queued before the latest seek.
                guard self.pendingSeek == nil else { return }
                let seconds = newPlayer.currentTime().seconds
                if seconds.isFinite { self.currentTime = max(0, seconds) }
                let itemDuration = newPlayer.currentItem?.duration.seconds ?? 0
                self.duration = itemDuration.isFinite ? max(0, itemDuration) : 0
                self.scheduleProgressSave()
                self.updateNowPlaying()
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handlePlaybackEnded() }
        }

        let saved = resume ? UserDefaults.standard.double(forKey: progressKey(for: source.id)) : 0
        currentTime = saved
        if saved > 0 {
            newPlayer.seek(to: CMTime(seconds: saved, preferredTimescale: 600))
        }
        configureAudioSession()
        if autoplay { play() } else { updateNowPlaying() }
    }

    func unload() {
        saveProgress()
        tearDownCurrentPlayer(save: false)
        queue = []
        currentItemID = nil
        title = "Nada reproduzindo"
        artist = ""
        album = ""
        artworkURL = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        bookmarks = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func play() {
        guard player != nil else { return }
        configureAudioSession()
        player?.play()
        player?.rate = speed
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        player?.pause()
        isPlaying = false
        saveProgress()
        updateNowPlaying()
    }

    func toggle() { isPlaying ? pause() : play() }

    func seek(_ seconds: Double) {
        guard let player, seconds.isFinite else { return }
        let value = max(0, duration > 0 ? min(seconds, duration) : seconds)
        let request = UUID()
        pendingSeek = request
        currentTime = value
        saveProgress()
        updateNowPlaying()
        player.seek(to: CMTime(seconds: value, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self, weak player] finished in
            Task { @MainActor in
                guard let self, let player, self.player === player, self.pendingSeek == request else { return }
                self.pendingSeek = nil
                if !finished {
                    let actual = player.currentTime().seconds
                    guard actual.isFinite else { return }
                    self.currentTime = max(0, actual)
                    self.saveProgress()
                    self.updateNowPlaying()
                }
            }
        }
    }

    func skip(_ seconds: Double) { seek(currentTime + seconds) }

    func setSpeed(_ value: Float) {
        let safeValue = min(max(value, 0.5), 3)
        speed = safeValue
        if kind == .audiobook { audiobookSpeed = safeValue }
        if isPlaying { player?.rate = safeValue }
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if repeatMode == .one {
            seek(0)
            play()
            return
        }
        let index: Int
        if isShuffling, queue.count > 1 {
            let candidates = queue.indices.filter { queue[$0].id != currentItemID }
            index = candidates.randomElement() ?? 0
        } else {
            let current = queue.firstIndex { $0.id == currentItemID } ?? -1
            let candidate = current + 1
            if candidate >= queue.count {
                guard repeatMode == .all else { pause(); seek(0); return }
                index = 0
            } else {
                index = candidate
            }
        }
        let source = queue[index]
        prepare(source, autoplay: true, resume: source.kind == .audiobook)
    }

    func previous() {
        if currentTime > 5 {
            seek(0)
            return
        }
        guard !queue.isEmpty else { return }
        let current = queue.firstIndex { $0.id == currentItemID } ?? 0
        let index = current > 0 ? current - 1 : (repeatMode == .all ? queue.count - 1 : 0)
        let source = queue[index]
        prepare(source, autoplay: true, resume: source.kind == .audiobook)
    }

    func toggleShuffle() { isShuffling.toggle() }

    func cycleRepeatMode() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    var currentBookmark: Double? {
        let position = currentTime.rounded()
        guard let nearest = bookmarks.min(by: { abs($0 - position) < abs($1 - position) }),
              abs(nearest - position) < 2 else { return nil }
        return nearest
    }

    func toggleBookmark() {
        guard let id = currentItemID else { return }
        if let existing = currentBookmark {
            removeBookmark(existing)
            return
        }
        let value = max(0, currentTime.rounded())
        bookmarks.append(value)
        bookmarks.sort()
        persistBookmarks(bookmarks, for: id)
    }

    func removeBookmark(_ value: Double) {
        guard let id = currentItemID else { return }
        bookmarks.removeAll { $0 == value }
        persistBookmarks(bookmarks, for: id)
    }

    func startSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        let interval = TimeInterval(minutes * 60)
        sleepTimerEnd = Date().addingTimeInterval(interval)
        sleepTimerRemaining = interval
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateSleepTimer() }
        }
    }

    func cancelSleepTimer() {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepTimerEnd = nil
        sleepTimerRemaining = 0
    }

    func updateRemoteSkipInterval(_ seconds: Int) {
        let interval = NSNumber(value: max(1, seconds))
        let commands = MPRemoteCommandCenter.shared()
        commands.skipForwardCommand.preferredIntervals = [interval]
        commands.skipBackwardCommand.preferredIntervals = [interval]
    }

    private func updateSleepTimer() {
        guard let end = sleepTimerEnd else { return }
        sleepTimerRemaining = max(0, end.timeIntervalSinceNow)
        if sleepTimerRemaining <= 0 {
            pause()
            cancelSleepTimer()
        }
    }

    private func handlePlaybackEnded() {
        if repeatMode == .one {
            seek(0)
            play()
        } else {
            next()
        }
    }

    private func configureAudioSession() {
        do {
            let mode: AVAudioSession.Mode = kind == .audiobook ? .spokenAudio : .default
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: mode)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            NSLog("Audiamp: unable to activate audio session: %@", error.localizedDescription)
        }
    }

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        let storedInterval = UserDefaults.standard.integer(forKey: "audiamp.skipInterval")
        updateRemoteSkipInterval(storedInterval == 0 ? 15 : storedInterval)
        commands.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.play() }
            return .success
        }
        commands.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        commands.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        commands.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        commands.skipForwardCommand.addTarget { [weak self] event in
            let seconds = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.skip(seconds) }
            return .success
        }
        commands.skipBackwardCommand.addTarget { [weak self] event in
            let seconds = (event as? MPSkipIntervalCommandEvent)?.interval ?? 15
            Task { @MainActor in self?.skip(-seconds) }
            return .success
        }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(event.positionTime) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard currentItemID != nil else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: speed
        ]
        if !artist.isEmpty { info[MPMediaItemPropertyArtist] = artist }
        if !album.isEmpty { info[MPMediaItemPropertyAlbumTitle] = album }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func saveProgress() {
        guard let id = currentItemID else { return }
        UserDefaults.standard.set(currentTime, forKey: progressKey(for: id))
    }

    private func scheduleProgressSave() {
        resumeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.saveProgress() }
        }
        resumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func progressKey(for id: String) -> String { "position:" + id }
    private func bookmarkKey(for id: String) -> String { "bookmarks:" + id }

    private func loadBookmarks(for id: String) -> [Double] {
        UserDefaults.standard.array(forKey: bookmarkKey(for: id)) as? [Double] ?? []
    }

    private func persistBookmarks(_ values: [Double], for id: String) {
        UserDefaults.standard.set(values, forKey: bookmarkKey(for: id))
    }

    private func tearDownCurrentPlayer(save: Bool) {
        if save { saveProgress() }
        pendingSeek = nil
        resumeWork?.cancel()
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player?.pause()
        player = nil
        isPlaying = false
    }

    deinit {
        resumeWork?.cancel()
        sleepTimer?.invalidate()
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }
}

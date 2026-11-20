import Foundation
import AVFoundation
import MediaPlayer

final class AudioPlayer: ObservableObject {
    @Published var title = "Nenhum audiobook"
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var duration: Double = 0
    @Published var speed: Float = 1
    private var player: AVPlayer?
    private var observer: Any?
    private var currentURL: URL?
    private var scopedURL: URL?
    @Published var currentBookID: String?
    private var resumeWork: DispatchWorkItem?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        configureRemoteCommands()
    }

    func load(_ url: URL, bookID: String? = nil, displayTitle: String? = nil, autoplay: Bool = true) {
        saveProgress()
        resumeWork?.cancel()
        if let old = scopedURL { old.stopAccessingSecurityScopedResource() }
        scopedURL = url.startAccessingSecurityScopedResource() ? url : nil
        if let observer, let player { player.removeTimeObserver(observer) }
        observer = nil
        player?.pause()
        currentURL = url
        currentBookID = bookID ?? url.lastPathComponent
        title = displayTitle ?? url.deletingPathExtension().lastPathComponent
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        if let player {
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] time in
                guard let self else { return }
                self.currentTime = max(0, time.seconds.isFinite ? time.seconds : 0)
                let seconds = player.currentItem?.duration.seconds ?? 0
                self.duration = seconds.isFinite ? max(0, seconds) : 0
                self.scheduleProgressSave()
                self.updateNowPlaying()
            }
        }
        let saved = UserDefaults.standard.double(forKey: progressKey)
        currentTime = saved
        player?.seek(to: CMTime(seconds: saved, preferredTimescale: 600))
        if autoplay { play() } else { isPlaying = false; updateNowPlaying() }
    }

    private func saveProgress() {
        guard currentBookID != nil else { return }
        UserDefaults.standard.set(currentTime, forKey: progressKey)
    }

    func unload() {
        saveProgress()
        resumeWork?.cancel()
        if let observer, let player { player.removeTimeObserver(observer) }
        observer = nil
        player?.pause()
        player = nil
        currentBookID = nil
        currentURL = nil
        title = "Nenhum audiobook"
        isPlaying = false
        currentTime = 0
        duration = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private var progressKey: String { "position:" + (currentBookID ?? "") }

    private func scheduleProgressSave() {
        resumeWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.currentBookID != nil else { return }
            UserDefaults.standard.set(self.currentTime, forKey: self.progressKey)
        }
        resumeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    func play() {
        guard player != nil else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            NSLog("Audiamp: unable to activate playback audio session: %@", error.localizedDescription)
        }
        player?.play()
        player?.rate = speed
        isPlaying = player != nil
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
        guard seconds.isFinite else { return }
        let value = max(0, duration > 0 ? min(seconds, duration) : seconds)
        player?.seek(to: CMTime(seconds: value, preferredTimescale: 600))
        currentTime = value
        UserDefaults.standard.set(value, forKey: progressKey)
        updateNowPlaying()
    }

    func skip(_ seconds: Double) { seek(currentTime + seconds) }

    func setSpeed(_ value: Float) {
        speed = value
        if isPlaying { player?.rate = value }
        updateNowPlaying()
    }

    private func configureRemoteCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak self] _ in self?.play(); return .success }
        commands.pauseCommand.addTarget { [weak self] _ in self?.pause(); return .success }
        commands.skipForwardCommand.preferredIntervals = [NSNumber(value: UserDefaults.standard.integer(forKey: "audiamp.skipInterval") == 0 ? 15 : UserDefaults.standard.integer(forKey: "audiamp.skipInterval"))]
        commands.skipBackwardCommand.preferredIntervals = commands.skipForwardCommand.preferredIntervals
        commands.skipForwardCommand.addTarget { [weak self] _ in self?.skip(Double(UserDefaults.standard.integer(forKey: "audiamp.skipInterval") == 0 ? 15 : UserDefaults.standard.integer(forKey: "audiamp.skipInterval"))); return .success }
        commands.skipBackwardCommand.addTarget { [weak self] _ in self?.skip(-Double(UserDefaults.standard.integer(forKey: "audiamp.skipInterval") == 0 ? 15 : UserDefaults.standard.integer(forKey: "audiamp.skipInterval"))); return .success }
        commands.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(event.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? speed : 0
        ]
    }

    deinit {
        resumeWork?.cancel()
        if let observer, let player { player.removeTimeObserver(observer) }
        scopedURL?.stopAccessingSecurityScopedResource()
    }
}

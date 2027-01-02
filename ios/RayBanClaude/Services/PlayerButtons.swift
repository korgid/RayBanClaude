import MediaPlayer

/// The buttons of earphones and glasses and the player on the lock screen, for the reading and the stories of a walk. iOS gives them only to an app whose
/// sound does not mix with others (`AudioSessionManager.ownsButtons`), so this is a choice in Settings
@MainActor
final class PlayerButtons {
    struct Shown: Equatable {
        let title: String
        var artist = tr("Minja · reading", "민자 · 독서")
        let plays: Bool
        let rate: Float
        let canGoBack: Bool
        let canGoOn: Bool
    }

    private var shown: Shown?
    private var targets: [(MPRemoteCommand, Any)] = []
    var onToggle: () -> Void = {}
    var onJump: (PagePlace.Jump) -> Void = { _ in }

    func show(_ now: Shown) {
        guard now != shown else { return }
        shown = now
        begin()
        let center = MPRemoteCommandCenter.shared()
        center.previousTrackCommand.isEnabled = now.canGoBack
        center.nextTrackCommand.isEnabled = now.canGoOn
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: now.title,
            MPMediaItemPropertyArtist: now.artist,
            MPNowPlayingInfoPropertyPlaybackRate: now.plays ? Double(now.rate) : 0
        ]
    }

    func end() {
        guard shown != nil else { return }
        shown = nil
        targets.forEach { $0.0.removeTarget($0.1) }
        targets = []
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    private func begin() {
        guard targets.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        // A silent sound keeps the app running while the reading is stopped, so iOS may send "pause" for "go on": each one turns it round
        [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand].forEach { take($0) { $0.onToggle() } }
        take(center.previousTrackCommand) { $0.onJump(.previous) }
        take(center.nextTrackCommand) { $0.onJump(.next) }
    }

    private func take(_ command: MPRemoteCommand, _ does: @escaping @MainActor (PlayerButtons) -> Void) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] _ in
            Task { @MainActor in if let self { does(self) } }
            return .success
        }
        targets.append((command, target))
    }
}

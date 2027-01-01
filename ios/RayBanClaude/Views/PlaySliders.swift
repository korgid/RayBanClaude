import AVFoundation
import SwiftUI

/// Where the voice is on the page that is being read: moved by the finger, it reads on from there
struct PageSlider: View {
    let place: SessionViewModel.PagePlace
    let onMove: (Int) -> Void
    /// While the finger is on it, the voice does not move it
    @State private var held: Double?

    private var last: Double { Double(max(place.steps - 1, 1)) }
    private var shown: Double { min(held ?? Double(place.step), last) }

    var body: some View {
        HStack(spacing: 10) {
            Slider(value: Binding(get: { shown }, set: { held = $0 }), in: 0...last, step: 1) { isMoving in
                guard !isMoving, let target = held else { return }
                held = nil
                onMove(Int(target))
            }
            .tint(Color.hudViolet)
            .accessibilityLabel(tr("Place on the page", "페이지에서 읽는 위치"))
            // The place on the page, not a page number
            Text((place.page.map { "\($0)쪽 · " } ?? "") + "\(Int(shown) + 1)/\(place.steps)")
                .font(.system(size: 13).monospacedDigit())
                .foregroundStyle(Color.hudMuted)
        }
    }
}

/// Plays the kept sound of a reading, also with a locked iPhone
@MainActor
final class RecordPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var file: URL?
    @Published private(set) var isPlaying = false
    @Published private(set) var time: TimeInterval = 0
    /// The file that could not be opened
    @Published private(set) var failed: URL?
    /// A book is being read: it is told when a record plays, and the sound stays the way the reading needs it
    var isReading: () -> Bool = { false }
    var onPlays: (Bool) -> Void = { _ in }
    private var player: AVAudioPlayer?
    private var clock: Timer?

    var length: TimeInterval { player?.duration ?? 0 }

    func toggle(_ url: URL) {
        if file == url, let player {
            if isPlaying {
                player.pause()
                rest()
            } else {
                start(player)
            }
            return
        }
        stop()
        failed = nil
        guard let made = try? AVAudioPlayer(contentsOf: url), made.duration > 0 else {
            failed = url
            return
        }
        made.delegate = self
        player = made
        file = url
        time = 0
        start(made)
    }

    func seek(to target: TimeInterval) {
        guard let player else { return }
        player.currentTime = min(max(target, 0), max(player.duration - 0.1, 0))
        time = player.currentTime
    }

    func stop() {
        guard player != nil else { return }
        player?.stop()
        player = nil
        file = nil
        time = 0
        rest()
    }

    private func start(_ player: AVAudioPlayer) {
        // Playback only: full sound on the glasses, no microphone, Meta stays free
        onPlays(true)
        if !isReading(), !AudioSessionManager.shared.quiet { AudioSessionManager.shared.enterQuiet() }
        guard player.play() else {
            failed = player.url
            return rest()
        }
        isPlaying = true
        clock = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let player = self.player else { return }
                self.time = player.currentTime
                // A call or another app has taken the sound
                if self.isPlaying, !player.isPlaying { self.rest() }
            }
        }
    }

    private func rest() {
        clock?.invalidate()
        clock = nil
        isPlaying = false
        let goesOn = isReading()
        onPlays(false)
        if !goesOn { AudioSessionManager.shared.deactivate() }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
            self.time = 0
            self.rest()
        }
    }
}

/// One sound of a reading: play, slider, a quarter of a minute back and forth
struct RecordRow: View {
    let file: URL
    let title: String
    @ObservedObject var player: RecordPlayer
    @State private var held: TimeInterval?

    private static let jump: TimeInterval = 15
    private var isOpen: Bool { player.file == file }
    private var shown: TimeInterval { held ?? player.time }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button { player.toggle(file) } label: {
                    Label(title, systemImage: isOpen && player.isPlaying ? "pause.circle.fill" : "play.circle")
                }
                Spacer()
                ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.labelStyle(.iconOnly)
            }
            if player.failed == file {
                Text(tr("This sound cannot be played. It may still be being written.", "이 소리는 지금 열 수 없어요. 아직 저장하는 중일 수 있으니 잠시 뒤에 다시 눌러 주세요."))
                    .font(.footnote).foregroundStyle(Color.hudBad)
            }
            if isOpen {
                Slider(value: Binding(get: { min(shown, player.length) }, set: { held = $0 }), in: 0...max(player.length, 1)) { isMoving in
                    guard !isMoving, let target = held else { return }
                    player.seek(to: target)
                    held = nil
                }
                .accessibilityLabel(tr("Position", "재생 위치"))
                HStack {
                    Text(Self.clock(shown))
                    Spacer()
                    Button { player.seek(to: player.time - Self.jump) } label: { Image(systemName: "gobackward.15").font(.title3) }
                    Button { player.seek(to: player.time + Self.jump) } label: { Image(systemName: "goforward.15").font(.title3) }
                    Spacer()
                    Text(Self.clock(player.length))
                }
                .font(.footnote.monospacedDigit())
            }
        }
        .buttonStyle(.pressTinted)
    }

    private static func clock(_ time: TimeInterval) -> String {
        let seconds = Int(time.rounded())
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}

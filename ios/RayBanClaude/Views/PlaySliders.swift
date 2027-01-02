import AVFoundation
import SwiftUI

/// The player of a reading: what is being said, the place on the page, play and stop, back and forward, speed
/// (user, 2027-01-01: "멈추기 재생 등 일반 재생 플레이어처럼")
struct ReadingPlayer: View {
    @ObservedObject var viewModel: SessionViewModel
    /// The page above shows the text already
    var showsText = true
    /// While the finger is on it, the voice does not move it
    @State private var held: Double?

    private var place: PagePlace? { viewModel.pagePlace }
    private var last: Double { Double(max((place?.steps ?? 1) - 1, 1)) }
    private var shown: Double { min(held ?? Double(place?.step ?? 0), last) }
    private var reads: Bool { viewModel.config.readingMode == .aloud }

    var body: some View {
        VStack(spacing: 8) {
            if showsText || held != nil, let text = held.flatMap({ place?.moved(to: Int($0)).text }) ?? place?.text {
                Text(text)
                    .font(.system(size: 18))
                    .foregroundStyle(Color.hudInk)
                    .lineLimit(2, reservesSpace: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Slider(value: Binding(get: { shown }, set: { held = $0 }), in: 0...last, step: 1) { isMoving in
                guard !isMoving, let target = held else { return }
                held = nil
                viewModel.movePage(to: Int(target))
            }
            .tint(Color.hudViolet)
            .disabled((place?.steps ?? 0) < 2 || viewModel.takesPictures)
            .accessibilityLabel(tr("Place on the page", "페이지에서 읽는 위치"))
            HStack {
                // The place on the page, not a page number
                Text([place?.page.map { tr("p. \($0)", "\($0)쪽") }, place.map { "\(min(Int(shown) + 1, max($0.steps, 1)))/\($0.steps)" }].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 15).monospacedDigit())
                    .foregroundStyle(Color.hudMuted)
                Spacer()
                speed
            }
            HStack(spacing: 0) {
                if place?.hasText != false {
                    jump(.previousNote, "lightbulb", tr("Explanation", "이전 설명"), back: true)
                    jump(.previous, "backward.end.fill", tr("Sentence", "이전 문장"))
                } else {
                    jump(.previous, "backward.end.fill", tr("Explanation", "이전 설명"))
                }
                Button { viewModel.playOrPause() } label: {
                    Image(systemName: viewModel.readingStands ? "play.fill" : "pause.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Color.hudBackground)
                        .frame(width: 66, height: 66)
                        .background(Color.hudInk, in: Circle())
                        .contentShape(Circle())
                }
                .accessibilityLabel(viewModel.readingStands ? tr("Go on", "이어 듣기") : tr("Stop", "멈춤"))
                .frame(maxWidth: .infinity)
                if place?.hasText != false {
                    jump(.next, "forward.end.fill", tr("Sentence", "다음 문장"))
                    jump(.nextNote, "lightbulb", tr("Explanation", "다음 설명"))
                } else {
                    jump(.next, "forward.end.fill", tr("Explanation", "다음 설명"))
                }
            }
        }
        .buttonStyle(.press)
    }

    private func jump(_ jump: PagePlace.Jump, _ icon: String, _ title: String, back: Bool = false) -> some View {
        let isNote = icon == "lightbulb"
        return Button { viewModel.jump(jump) } label: {
            VStack(spacing: 5) {
                HStack(spacing: 2) {
                    if isNote, back { Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)) }
                    Image(systemName: icon).font(.system(size: 22, weight: .medium))
                    if isNote, !back { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)) }
                }
                .frame(height: 28)
                Text(title).font(.system(size: 13)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.hudInk)
            .frame(maxWidth: .infinity, minHeight: 60)
            .contentShape(Rectangle())
        }
        .disabled(place?.target(jump) == nil || viewModel.takesPictures)
    }

    private var speed: some View {
        let config = viewModel.config
        return Menu {
            if reads {
                Picker(tr("Reading speed", "읽는 속도"), selection: Binding(get: { config.readingSpeed }, set: { viewModel.setReadingSpeed($0) })) {
                    ForEach(ReadingSpeed.allCases) { Text(tr($0.english, $0.korean)).tag($0) }
                }
                .pickerStyle(.menu)
            }
            if !reads || config.readingNotes != .none {
                Picker(tr("Speed of the explanations", "설명하는 속도"), selection: Binding(get: { config.readingNoteRate }, set: { viewModel.setNoteSpeed($0) })) {
                    ForEach(ReadingSpeed.allCases) { Text(tr($0.english, $0.korean)).tag($0) }
                }
                .pickerStyle(.menu)
            }
        } label: {
            let now = reads ? config.readingSpeed : config.readingNoteRate
            Label(tr(now.english, now.korean), systemImage: "speedometer")
                .font(.system(size: 16, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.hudInk)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(Color.hudBubble, in: Capsule())
        }
        .accessibilityLabel(tr("Speed", "재생 속도"))
    }
}

/// The same in one row, so that the screen belongs to the text (user, 2027-01-02); "펼치기" shows everything
struct SmallReadingPlayer: View {
    @ObservedObject var viewModel: SessionViewModel
    let isByHand: Bool
    let onOpen: () -> Void

    private var place: PagePlace? { viewModel.pagePlace }
    private var share: Double { place.map { Double(min($0.step + 1, $0.steps)) / Double(max($0.steps, 1)) } ?? 0 }

    var body: some View {
        VStack(spacing: 4) {
            ProgressView(value: share).tint(Color.hudViolet).accessibilityHidden(true)
            HStack(spacing: 0) {
                item("backward.end.fill", tr("Back", "이전")) { viewModel.jump(.previous) }
                    .disabled(place?.target(.previous) == nil || viewModel.takesPictures)
                item(viewModel.readingStands ? "play.fill" : "pause.fill", viewModel.readingStands ? tr("Play", "재생") : tr("Stop", "멈춤"), isMain: true) { viewModel.playOrPause() }
                item("forward.end.fill", tr("Next", "다음")) { viewModel.jump(.next) }
                    .disabled(place?.target(.next) == nil || viewModel.takesPictures)
                item("lightbulb", tr("Explain", "설명")) { viewModel.explainNow() }
                item("pencil.line", tr("Copy", "필사")) { viewModel.pickSentence() }
                // Needed after every page
                if isByHand {
                    item("camera", tr("Picture", "촬영")) { viewModel.analyzePage() }.disabled(viewModel.takesPictures)
                }
                item("chevron.up", tr("More", "펼치기"), action: onOpen)
            }
        }
        .buttonStyle(.press)
    }

    private func item(_ icon: String, _ title: String, isMain: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: isMain ? 26 : 20, weight: .semibold)).frame(height: 27)
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.hudInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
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
    /// A meeting or a translation needs the microphone: a record would take it away, and the rest would not be written down
    var isMeeting: () -> Bool = { false }
    @Published private(set) var waitsForMeeting: URL?
    var onPlays: (Bool) -> Void = { _ in }
    private var player: AVAudioPlayer?
    private var clock: Timer?

    var length: TimeInterval { player?.duration ?? 0 }

    func toggle(_ url: URL) {
        waitsForMeeting = nil
        guard !isMeeting() else {
            waitsForMeeting = url
            return
        }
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
            if player.waitsForMeeting == file {
                Text(tr("Not while a meeting is being listened to.", "회의나 번역을 듣는 동안에는 재생할 수 없어요. 듣기를 마친 뒤에 눌러 주세요."))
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

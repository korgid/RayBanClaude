import Foundation
import Speech
import AVFoundation
import UIKit

// MARK: - ElevenLabs voices (optional, paid)

struct ElevenLabsVoice: Identifiable, Hashable {
    let id: String
    let name: String
    let description: String

    /// With the eleven_flash_v2_5 model, all voices also speak German.
    static let allVoices: [ElevenLabsVoice] = [
        ElevenLabsVoice(id: "XB0fDUnXU5powFXDhCwa", name: "Charlotte", description: tr("Warm, female", "따뜻한 여성")),
        ElevenLabsVoice(id: "21m00Tcm4TlvDq8ikWAM", name: "Rachel", description: tr("Calm, female", "차분한 여성")),
        ElevenLabsVoice(id: "EXAVITQu4vr4xnSDxMaL", name: "Sarah", description: tr("Soft, female", "부드러운 여성")),
        ElevenLabsVoice(id: "MF3mGyEYCl7XYWbV9V6O", name: "Elli", description: tr("Young, female", "젊은 여성")),
        ElevenLabsVoice(id: "29vD33N1CtxCmqQRPOHJ", name: "Drew", description: tr("Balanced, male", "균형 잡힌 남성")),
        ElevenLabsVoice(id: "2EiwWnXFnvU5JabPnv8n", name: "Clyde", description: tr("Deep, male", "낮은 남성")),
        ElevenLabsVoice(id: "TxGEqnHWrfWFTfGW9XjX", name: "Josh", description: tr("Young, male", "젊은 남성")),
        ElevenLabsVoice(id: "pNInz6obpgDQGcFmaJgB", name: "Adam", description: tr("Clear, male", "또렷한 남성")),
    ]

    static func voice(for id: String) -> ElevenLabsVoice {
        allVoices.first { $0.id == id } ?? allVoices[0]
    }
}

/// Direct ElevenLabs call from the iPhone (gateway mode only; in channel mode the PC generates the audio)
struct ElevenLabsTTSClient {
    let apiKey: String

    func synthesize(text: String, voiceId: String) async throws -> Data {
        guard let url = URL(string: "https://api.elevenlabs.io/v1/text-to-speech/\(voiceId)/stream") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.timeoutInterval = 15
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "text": String(text.prefix(2500)),
            "model_id": "eleven_flash_v2_5",
            "voice_settings": ["stability": 0.5, "similarity_boost": 0.75],
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            // Provider error text only goes to the log, not the UI
            print("[Speech] ElevenLabs error: \(String(data: data, encoding: .utf8) ?? "-")")
            throw URLError(.badServerResponse)
        }
        return data
    }
}

// MARK: - MP3 playback

@MainActor
final class AudioDataPlayer: NSObject, AVAudioPlayerDelegate {
    static let shared = AudioDataPlayer()
    private var player: AVAudioPlayer?
    private var completion: (() -> Void)?
    private var next: (data: Data, player: AVAudioPlayer)?
    /// The last sound was not heard to its end, and starting it again did not help either
    private(set) var failed = false
    private static let look: UInt64 = 500_000_000
    private static let patience = 6

    /// Another app's alert or a change of the route can stop a sound without iOS telling anybody: whoever waits for its end
    /// would wait for ever. Silent at two looks in a row: from its beginning once more
    private func watch(_ watched: AVAudioPlayer) {
        Task { [weak self] in
            var silent = 0
            while true {
                try? await Task.sleep(nanoseconds: Self.look)
                guard let self, self.player === watched else { return }
                guard !watched.isPlaying, !self.isHeld else { silent = 0; continue }
                silent += 1
                guard silent > 1 else { continue }
                guard silent <= Self.patience else {
                    self.failed = true
                    self.finish()
                    return
                }
                self.next?.player.stop() // it was to follow at a moment that is no longer right
                self.next = nil
                watched.currentTime = 0
                if (try? AudioSessionManager.shared.configureForVoiceChat()) != nil { watched.play() }
            }
        }
    }

    /// Stopped in the middle because the user begins to speak
    private(set) var isHeld = false
    /// The word that was cut off is heard once more
    private static let backUp: TimeInterval = 0.4

    func hold() {
        guard !isHeld, let player else { return }
        isHeld = true
        next?.player.stop()
        next = nil
        player.pause()
    }

    func goOn() {
        guard isHeld else { return }
        isHeld = false
        guard let player else { return }
        player.currentTime = max(0, player.currentTime - Self.backUp)
        player.play() // refused right now: `watch` tries again
    }

    /// Seconds until the sound that is being heard is over; nil: nothing is heard
    var left: TimeInterval? {
        guard let player, player.isPlaying else { return nil }
        return max(0, player.duration - player.currentTime)
    }

    /// This one follows to the moment on the end of the current one. Started only when that has reported its end, every
    /// sentence of a book would begin a noticeable time later (session, new player, start of the sound)
    func lineUp(_ data: Data) {
        guard next == nil, let left, let player, let follower = try? AVAudioPlayer(data: data) else { return }
        follower.delegate = self
        guard follower.prepareToPlay(), follower.play(atTime: player.deviceCurrentTime + left) else { return }
        next = (data, follower)
    }

    /// Plays in the existing voice chat session – no switching to `.playback`
    /// (that broke the Bluetooth route on the glasses).
    func play(data: Data, completion: @escaping () -> Void) {
        let ready = next?.data == data ? next?.player : nil
        if ready != nil { next = nil }
        stop()
        failed = false
        do {
            // Lined up behind the last one: it is sounding already, or begins in the right moment by itself
            if let ready, ready.isPlaying {
                player = ready
                self.completion = completion
                watch(ready)
                return
            }
            let player = try ready ?? AVAudioPlayer(data: data)
            player.delegate = self
            self.player = player
            self.completion = completion
            // Not given right now (a call is just ending, an alert sounds): `watch` tries again
            if (try? AudioSessionManager.shared.configureForVoiceChat()) != nil { player.play() }
            watch(player)
        } catch {
            print("[Audio] Playback failed: \(error)")
            failed = true
            completion()
        }
    }

    /// Cancels without triggering the completion callback (otherwise listening would start twice).
    func stop() {
        completion = nil
        isHeld = false
        player?.stop()
        player = nil
        next?.player.stop()
        next = nil
    }

    private func finish() {
        let done = completion
        completion = nil
        player = nil
        done?()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor in self.finish(ended) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor in self.finish(ended) }
    }

    /// An older or a waiting sound must not end the one that is being heard
    private func finish(_ ended: ObjectIdentifier) {
        guard let player, ObjectIdentifier(player) == ended else { return }
        finish()
    }
}

// MARK: - Speech input and output

/// Listening mode: standby (waits for “Hey Claude”/“Claudi”) or command (records the sentence).
enum ListenMode: Equatable {
    case standby
    case command
    /// Meeting briefing: transcribes continuously and hands over sentence by sentence
    case meeting
}

@MainActor
final class SpeechManager: NSObject, ObservableObject {
    @Published private(set) var transcribedText: String = ""
    @Published private(set) var listenMode: ListenMode?
    @Published private(set) var isSpeaking: Bool = false {
        didSet { updateHolding() }
    }

    var isListening: Bool { listenMode != nil }
    /// Waiting for a command or hearing one – also in the short gap in which the recognition is started again
    var isTakingCommand: Bool { listenMode == .command || isReopening }
    private var isReopening = false

    /// Recognized command after a speech pause
    var onSpeechPause: ((String) -> Void)?
    /// Wake word recognized – the command is now being recorded
    var onWakeWord: (() -> Void)?
    /// Speech output finished naturally (not on cancellation)
    var onSpeechFinished: (() -> Void)?
    /// Short diagnostic note when the PC's voice audio could not be used (shown in the transcript)
    var onVoiceNote: ((String) -> Void)?
    /// Command listening ended without a command (error, timeout, nothing said)
    var onListeningStopped: ((String?) -> Void)?
    /// The user spoke while the answer was being read out: speech has stopped. The parameter is what was
    /// heard so far (empty after a bare "stop" word or the wake word alone)
    var onBargeIn: ((String) -> Void)?
    /// "Hey Meta" was heard: listening and speech have stopped, the microphone has to go back to the glasses
    var onMetaCalled: (() -> Void)?
    /// Listen for the user while an answer is spoken (Settings)
    var bargeInEnabled = true

    /// Wake word active? Then it returns to standby after every command.
    var wakeWordEnabled = false
    /// Meeting briefing running: the resting state is then "transcribe the meeting" instead of the wake word
    var meetingMode = false {
        didSet {
            meetingRouteNoted = false
            meetingStartFailures = 0
            if meetingMode {
                meetingRecognitions = 0
                meetingStaleRestarts = 0
                meetingRecordingRestarts = 0
                meetingLastError = nil
                meetingCallbacks = 0
                meetingTextResults = 0
                recovery = MeetingRecovery()
                meetingLoudCarried = 0
                sink.resetCounters()
                sink.resetSoundStats()
                selfTestDone = false
                soundTexts = 0
                meetingSound = MeetingSound(rawValue: UserDefaults.standard.integer(forKey: Self.meetingSoundKey)) ?? .voice
                engineNoted = false
                if usesMeetingEngine { meetingListener.begin() }
            } else {
                let (written, end) = AsyncStream<Void>.makeStream()
                lastPieces = usesMeetingEngine ? [] : nil
                meetingListener.end { end.finish() }
                meetingRest = Task { [weak self] in
                    for await _ in written {}
                    guard let self, !self.meetingMode else { return [] }
                    defer { self.lastPieces = nil }
                    return self.lastPieces ?? []
                }
                moveModelsIn()
            }
            updateHolding()
        }
    }
    /// What was said in the last seconds of a meeting and is still being written down when it ends
    private(set) var meetingRest: Task<[String], Never>?
    private var lastPieces: [String]?
    /// Said before the user began a command, written down only now: part of the meeting, and never a command itself
    var onMeetingTalk: ((String) -> Void)?
    /// A piece of meeting speech: handed over sentence by sentence while the speaker is still talking
    var onMeetingSegment: ((String) -> Void)?
    /// How often a recognition was started in this meeting (for the note at the end)
    private var meetingRecognitions = 0
    /// Cuts the running meeting transcript into pieces and remembers what was already handed over
    private var segmenter = MeetingSegmenter()
    /// A pause this short already hands over what was said (the aide must be quick)
    private let meetingPause: TimeInterval = 0.8
    /// Start a fresh recognition at the next pause once the text is this long …
    private let meetingRestartChars = 600
    /// … and at the latest here, pause or not
    private let meetingHardRestartChars = 1500
    /// A recognition that ends is started again at once this many times in a row (nothing was heard, Apple's
    /// limit); only after that the pause grows
    private let meetingQuickRestarts = 5
    private let meetingQuickRestartDelay: TimeInterval = 0.05

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    /// Recording runs continuously (also with the iPhone locked) – only the recognition switches.
    /// It used to be stopped after every sentence; in the background iOS then won't let it restart.
    /// A fresh engine is made whenever the microphone was released or the route changed: an engine that has seen
    /// another microphone (glasses ↔ iPhone) keeps the old format and then fails to start, or crashes
    private var audioEngine = AVAudioEngine()
    private var engineObserver: NSObjectProtocol?
    /// One line per meeting about what the meeting is heard and spoken through (and why not, if it fails)
    private var meetingRouteNoted = false
    private var meetingStartFailures = 0
    private let meetingFailureNoteEvery = 5
    private let sink = RecognitionSink()
    /// The meeting's own recognition (`MeetingTranscriber`): Apple's wrote down nothing from the room
    private let meetingListener = MeetingListener()
    /// The model could not be opened: the meeting goes on with Apple's recognition
    private var engineFailed = false
    private var engineNoted = false
    /// The meeting is written down by the app's own recognition instead of Apple's
    var usesMeetingEngine: Bool { MeetingTranscriber.folder != nil && !engineFailed }

    // MARK: The models the iPhone has fetched

    private var arrivedModels: [EnginePack.Kind: (folder: String, isNew: Bool)] = [:]
    private var knownModels: Set<EnginePack.Kind> = []
    /// It is there and cannot be opened: is it damaged?
    var onModelUnopened: ((EnginePack.Kind) -> Void)?

    /// The app ended while it opened these
    var suspectModels: Set<EnginePack.Kind> {
        Set((MeetingTranscriber.endedWhileOpening ? [EnginePack.Kind.meeting] : []) + (naturalVoice.endedWhileOpening ? [.voice] : []))
    }

    /// Used from the next quiet moment on: neither the voice of a book nor the way a meeting is written down changes in the middle
    func modelArrived(_ kind: EnginePack.Kind, folder: String, isNew: Bool) {
        // Looked at because it could not be opened, and nothing is wrong with it: trying again would fail again
        guard isNew || !knownModels.contains(kind) else { return }
        knownModels.insert(kind)
        arrivedModels[kind] = (folder, isNew)
        moveModelsIn()
    }

    private func moveModelsIn() {
        guard !meetingMode, !readsBook, !arrivedModels.isEmpty else { return }
        if let voice = arrivedModels[.voice] { naturalVoice.moveIn(voice.folder, isNew: voice.isNew) }
        if let folder = arrivedModels[.meeting]?.folder {
            MeetingTranscriber.forgetOpening()
            MeetingTranscriber.folder = folder
            engineFailed = false
            meetingListener.tryAgain()
        }
        arrivedModels = [:]
    }
    private var tapInstalled = false
    /// Format the recording was set up with – a different microphone has a different one
    private var tapFormat: AVAudioFormat?
    private var languageCode: String = ClaudeConfig.defaultLanguage
    /// Chosen system voice identifier (empty = pick the best one automatically)
    private var appleVoiceId: String = ""

    private var elevenLabsClient: ElevenLabsTTSClient?
    private var elevenLabsVoiceId: String = ElevenLabsVoice.allVoices[0].id
    private let appleSynthesizer = AVSpeechSynthesizer()
    /// Separate synthesizer for short cues, so they never end or restart a spoken answer
    private let briefSynthesizer = AVSpeechSynthesizer()

    /// The app's own voice (Supertonic, on the iPhone). The iPhone's voice steps in wherever it cannot speak
    private let naturalVoice = NaturalVoice(folder: "", attemptsKey: "RayBanClaudeNaturalVoiceAttempts." + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))
    private var naturalVoiceOn = false
    private var naturalVoiceInterprets = false

    private var silenceTimer: Timer?
    private var noSpeechTimer: Timer?
    private var standbyRefreshTimer: Timer?
    private var pauseThreshold: TimeInterval = ClaudeConfig.defaultSpeechPause
    private var pauseHandled = false
    /// Command came via the wake word → only the part after it counts
    private var viaWakeWord = false
    /// Every recognition session gets a number – callbacks from old sessions are ignored
    private var generation = 0
    private var standbyRetries = 0
    private var restartToken = 0
    /// A restart of the listening is on its way – nobody else needs to start one
    private(set) var isRestartPending = false
    private var meetingLastResult = Date()
    private var meetingStaleRestarts = 0
    private var meetingRecordingRestarts = 0
    private var meetingLastError: String?
    /// How often the recognitions of this meeting reported anything, and how often that was text
    private var meetingCallbacks = 0
    private var meetingTextResults = 0
    /// What to do when sound comes in and no words come out
    private var recovery = MeetingRecovery()
    /// The recognition stayed without words through several fresh starts although somebody is talking
    /// Shorter pieces of sound while somebody speaks another language (for the interpretation)
    func setMeetingQuick(_ quick: Bool) { meetingListener.setQuick(quick) }

    var meetingIsDeaf: Bool { usesMeetingEngine ? meetingListener.counts.isDeaf : recovery.isDeaf }
    // MARK: Meeting: which way of preparing the sound brings words, and whether the recognizer works at all

    private static let meetingSoundKey = "RayBanClaudeMeetingSoundForm"
    private var meetingSound: MeetingSound = .voice
    /// Answers with text since this way of preparing the sound is in use
    private var soundTexts = 0

    private func soundName(_ sound: MeetingSound) -> String { tr(sound.english, sound.korean) }

    /// What the microphone delivered with the way in use, in words for the meeting's diagnostics
    private var soundReport: String {
        guard let stats = sink.soundStats else { return tr("sound not measured", "소리 측정값 없음") }
        let clipped = String(format: "%.1f", stats.clipped * 100)
        let loudness = Int((stats.loudness * 100).rounded())
        return tr("sound “\(soundName(meetingSound))”: \(clipped)% of it at the limit, average loudness \(loudness)%, \(stats.format), \(soundTexts) answers with text",
                  "소리 방식 ‘\(soundName(meetingSound))’: 한계에 닿아 찌그러진 비율 \(clipped)%, 평균 크기 \(loudness)%, \(stats.format), 글이 있는 응답 \(soundTexts)번")
    }

    /// A word arrived. Once enough came with a way of preparing the sound, the next meeting starts with it
    private func noteSoundWorks() {
        soundTexts += 1
        guard soundTexts == MeetingSound.textsToTrust, UserDefaults.standard.integer(forKey: Self.meetingSoundKey) != meetingSound.rawValue else { return }
        UserDefaults.standard.set(meetingSound.rawValue, forKey: Self.meetingSoundKey)
        onVoiceNote?(tr("Words come with the sound “\(soundName(meetingSound))” – the next meeting starts with it.",
                        "소리 방식 ‘\(soundName(meetingSound))’에서 글이 나와요. 다음 회의부터 이 방식으로 시작해요."))
    }

    /// Talk and no words with this way of handing over the sound: on to the next one. The fresh recognition gets
    /// what the deaf one received, in the new form
    private func switchMeetingSound() {
        let before = soundReport
        meetingSound = meetingSound.next
        soundTexts = 0
        sink.resetSoundStats()
        onVoiceNote?(tr("No words (\(before)) – trying the sound “\(soundName(meetingSound))”.",
                        "글이 오지 않아요 (\(before)). 소리를 넘기는 방식을 ‘\(soundName(meetingSound))’(으)로 바꿔 봐요."))
        finishMeetingSegment()
    }

    private var selfTestDone = false
    private var selfTestToken = 0
    private var selfTestRequest: SFSpeechAudioBufferRecognitionRequest?
    private var selfTestTask: SFSpeechRecognitionTask?
    private var selfTestSynthesizer: AVSpeechSynthesizer?
    private var selfTestFeed: SelfTestFeed?
    private var selfTestHeard = ""
    private var selfTestError: String?
    private let selfTestTimeout: TimeInterval = 8
    private static let selfTestSentence = "오늘 회의는 안전보건 교육 일정부터 확인하겠습니다"

    /// Is the recognizer itself all right? The iPhone makes a spoken sentence (nothing is played anywhere) and hands
    /// it to a recognition. Words come back: the recognizer works, and the trouble is the sound of the room.
    /// None: the recognizer itself is the trouble. Once per meeting, when the meeting stays without words; the room
    /// is recorded meanwhile and handed on afterwards.
    private func runSelfTest() {
        selfTestDone = true
        guard let recognizer = speechRecognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition,
              AVSpeechSynthesisVoice(language: languageCode) != nil else {
            onVoiceNote?(tr("Self-test of the recognizer not possible (no voice or recognizer for \(languageCode)).",
                            "인식기 자체 시험을 할 수 없어요 (\(languageCode) 음성 또는 인식기 없음)."))
            finishMeetingSegment()
            return
        }
        stopListening()
        // Keeps the watch from starting the listening in between
        isRestartPending = true
        // What the room sounded like until now: the tests below hand it to a recognition of their own
        selfTestRoom = sink.heldRecording
        startSelfTest(.speech, with: recognizer)
    }

    /// The three questions, one after the other: does the recognizer work at all (a synthesized sentence)? Does it
    /// write down the room when it gets the recording all at once, as the microphone delivered it? And at 16 kHz?
    private enum SelfTestStage: Equatable {
        case speech
        case room(MeetingSound)

        var next: SelfTestStage? {
            switch self {
            case .speech: return .room(.direct)
            case .room(.direct): return .room(.voice)
            case .room: return nil
            }
        }
    }

    private var selfTestStage = SelfTestStage.speech
    private var selfTestRoom: [AVAudioPCMBuffer] = []
    /// Writing down a recording of up to 20 s takes longer than one sentence
    private let roomTestTimeout: TimeInterval = 15

    private func startSelfTest(_ stage: SelfTestStage, with recognizer: SFSpeechRecognizer) {
        selfTestStage = stage
        selfTestToken += 1
        let token = selfTestToken
        selfTestHeard = ""
        selfTestError = nil
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = true
        selfTestRequest = request
        selfTestTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, token == self.selfTestToken, self.selfTestRequest != nil else { return }
                if let text, !text.isEmpty { self.selfTestHeard = text }
                if let failure { self.selfTestError = failure }
                if isFinal || failure != nil { self.finishSelfTest() }
            }
        }
        let feed = SelfTestFeed(request)
        selfTestFeed = feed
        var timeout = selfTestTimeout
        switch stage {
        case .speech:
            let synthesizer = AVSpeechSynthesizer()
            selfTestSynthesizer = synthesizer
            let utterance = AVSpeechUtterance(string: Self.selfTestSentence)
            utterance.voice = AVSpeechSynthesisVoice(language: languageCode)
            synthesizer.write(utterance, toBufferCallback: Self.selfTestCallback(feed))
        case .room(let sound):
            timeout = roomTestTimeout
            Self.feedRecording(selfTestRoom, as: sound, into: feed)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self, token == self.selfTestToken, self.selfTestRequest != nil else { return }
            self.finishSelfTest()
        }
    }

    /// The kept recording goes to the test's recognition all at once, off the main thread
    nonisolated private static func feedRecording(_ recording: [AVAudioPCMBuffer], as sound: MeetingSound, into feed: SelfTestFeed) {
        DispatchQueue.global(qos: .userInitiated).async {
            let shaper = SoundShaper(sound)
            recording.forEach { feed.take(shaper.shape($0)) }
            feed.close()
        }
    }

    /// Hands the synthesizer's sentence to the recognition. The synthesizer calls on its own thread and may still
    /// do so when the test is over – nothing is appended to a recognition that was closed
    private final class SelfTestFeed: @unchecked Sendable {
        private let lock = NSLock()
        private let request: SFSpeechAudioBufferRecognitionRequest
        private var closed = false

        init(_ request: SFSpeechAudioBufferRecognitionRequest) {
            self.request = request
        }

        /// The spoken sentence, piece by piece; an empty piece marks the end
        func take(_ buffer: AVAudioBuffer) {
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            lock.lock()
            defer { lock.unlock() }
            guard !closed else { return }
            guard pcm.frameLength > 0 else {
                closed = true
                request.endAudio()
                return
            }
            request.append(pcm)
        }

        func close() {
            lock.lock()
            defer { lock.unlock() }
            guard !closed else { return }
            closed = true
            request.endAudio()
        }
    }

    nonisolated private static func selfTestCallback(_ feed: SelfTestFeed) -> (AVAudioBuffer) -> Void {
        { buffer in feed.take(buffer) }
    }

    private func finishSelfTest() {
        guard selfTestRequest != nil else { return }
        selfTestFeed?.close()
        selfTestFeed = nil
        selfTestRequest = nil
        selfTestTask?.cancel()
        selfTestTask = nil
        selfTestSynthesizer = nil
        let failure = selfTestError ?? "-"
        let heard = selfTestHeard
        let seconds = Int(selfTestRoom.reduce(0.0) { $0 + ($1.format.sampleRate > 0 ? Double($1.frameLength) / $1.format.sampleRate : 0) }.rounded())
        if meetingMode {
            switch selfTestStage {
            case .speech:
                onVoiceNote?(heard.isEmpty
                    ? tr("Self-test: the recognizer did NOT write down a sentence spoken by the iPhone itself (error: \(failure)). The recognizer is the trouble, not the room.",
                         "자체 시험: 아이폰이 만든 음성 문장을 인식기가 받아쓰지 못했어요 (오류: \(failure)). 방 소리가 아니라 인식기 쪽 문제예요.")
                    : tr("Self-test: the recognizer wrote down a sentence spoken by the iPhone itself (“\(heard)”). The recognizer works.",
                         "자체 시험: 아이폰이 만든 음성 문장을 인식기가 받아썼어요 (“\(heard)”). 인식기는 정상이에요."))
            case .room(let sound):
                let form = soundName(sound)
                onVoiceNote?(heard.isEmpty
                    ? tr("Room test (\(form)): \(seconds) s of the room's recording, handed over at once – nothing written down (error: \(failure)).",
                         "방 소리 시험 (\(form)): 보관한 방 소리 \(seconds)초를 한꺼번에 넣었는데 받아쓰지 못했어요 (오류: \(failure)).")
                    : tr("Room test (\(form)): \(seconds) s of the room's recording, handed over at once – written down: “\(heard)”.",
                         "방 소리 시험 (\(form)): 보관한 방 소리 \(seconds)초를 한꺼번에 넣었더니 받아썼어요: “\(heard)”."))
            }
        }
        // The room is only tested when the recognizer works and there is a recording of it
        let speechFailed = selfTestStage == .speech && heard.isEmpty
        if meetingMode, !speechFailed, !selfTestRoom.isEmpty, let next = selfTestStage.next,
           let recognizer = speechRecognizer, recognizer.isAvailable {
            startSelfTest(next, with: recognizer)
            return
        }
        selfTestRoom = []
        isRestartPending = false
        guard meetingMode, listenMode == nil, !isSpeaking else { return }
        enterStandby()
    }

    /// Seconds of talk that earlier recognitions received and ended without a word
    private var meetingLoudCarried: Double = 0
    private let minLoudToCarry: Double = 1

    /// A meeting recognition ended by itself. If it received talk and returned no word, that talk goes to the next
    /// recognition, and it counts towards "deaf" – a recognition that ends empty again and again must not go unnoticed
    private func carryUnanswered() {
        let loud = sink.loudUnansweredSeconds
        guard loud >= minLoudToCarry else { return }
        meetingLoudCarried += loud
        sink.keepUnanswered()
    }

    /// Restart standby regularly: recognition via Apple's servers is limited to about a minute;
    /// on-device the limit doesn't apply – then less often (otherwise the text grows endlessly, and in the
    /// background every restart is more likely to fail)
    private let standbyRefreshInterval: TimeInterval = 50
    private let onDeviceStandbyRefreshInterval: TimeInterval = 240

    override init() {
        super.init()
        appleSynthesizer.delegate = self
        briefSynthesizer.delegate = self
        observeNaturalVoice()
        setLanguage(languageCode)
        observeEngine()
        meetingListener.onText = { [weak self] text in
            MainActor.assumeIsolated { self?.handleEngineText(text) }
        }
        meetingListener.onVoice = { [weak self] voice in
            MainActor.assumeIsolated {
                guard let self, self.hearsTalk, !self.meetingMode, self.listenMode == nil else { return }
                self.onReaderVoice?(voice)
            }
        }
        meetingListener.onFailure = { [weak self] in
            MainActor.assumeIsolated { self?.engineDidFail() }
        }
    }

    /// The app's own recognition wrote down a piece of the meeting
    private func handleEngineText(_ text: String) {
        if !meetingMode, lastPieces != nil {
            lastPieces?.append(text)
            return
        }
        if hearsTalk, !meetingMode, listenMode == nil {
            if MetaCall.isHeard(in: text) { return giveWayToMeta() }
            onReaderTalk?(text, recentlySaid.flatMap { echoes(of: $0) })
            return
        }
        if !meetingMode, listenMode == .command, let isAnswer {
            if MetaCall.isHeard(in: text) { return giveWayToMeta() }
            guard isAnswer(text), !pauseHandled else { return }
            transcribedText = text
            handlePause()
            return
        }
        guard meetingMode, usesMeetingEngine else { return }
        meetingLastResult = Date()
        meetingTextResults += 1
        if listenMode == .command { onMeetingTalk?(text) } else { handOver([text]) }
    }

    /// The model could not be opened (damaged app, no memory): Apple's recognition takes over, and the record says so
    private func engineDidFail() {
        guard !engineFailed else { return }
        engineFailed = true
        onModelUnopened?(.meeting)
        updateHolding()
        guard meetingMode else { return }
        onVoiceNote?(tr("The app's own recognition could not be started – going on with the iPhone's recognition.",
                        "앱 내장 받아쓰기를 시작하지 못해 아이폰 기본 받아쓰기로 계속해요."))
        if listenMode == .meeting {
            stopListening()
            enterStandby()
        }
    }

    /// Glasses connected/disconnected, phone call, etc.: the input format changes, the recording must be set up again
    private func observeEngine() {
        if let engineObserver { NotificationCenter.default.removeObserver(engineObserver) }
        engineObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.engineConfigurationChanged() }
        }
    }

    /// Between two recognitions the room keeps talking: in a meeting the recording is kept and handed to the next
    /// recognition. Not while the app itself speaks out loud – its own voice is no part of the meeting.
    private func updateHolding() {
        let ownVoiceInRoom = isSpeaking && !AudioSessionManager.shared.outputIsPrivate
        // The app's own recognition gets the sound directly; only Apple's needs the recording kept between two runs
        sink.setHolding(meetingMode && !usesMeetingEngine && !ownVoiceInRoom)
    }

    /// One line for the end of a meeting: how the listening went. Read it before the microphone is released
    var meetingListeningNote: String {
        if usesMeetingEngine { return engineNote }
        let counters = sink.counters
        let bridged = Int(counters.replayed.rounded())
        let lost = Int(counters.lost.rounded())
        let level = sink.loudestLevel.map { "\(Int(($0 * 100).rounded()))%" } ?? "?"
        let error = meetingLastError ?? "-"
        let settings = recovery.plain ? tr("plain", "기본") : tr("meeting", "회의용")
        let answers = tr("answers \(meetingCallbacks), with text \(meetingTextResults), settings \(settings)",
                         "인식기 응답 \(meetingCallbacks)번, 그중 글이 있는 응답 \(meetingTextResults)번, 인식 설정 \(settings)")
        let sound = soundReport
        return tr("Listening: \(meetingRecognitions) recognitions (\(meetingStaleRestarts) restarted for no result, recording set up again \(meetingRecordingRestarts) times), \(answers), \(bridged) s carried over, \(lost) s not carried over, loudest microphone level \(level), last recognition error: \(error). \(sound).",
                  "듣기 진단: 인식 \(meetingRecognitions)번 (결과가 없어 다시 시작 \(meetingStaleRestarts)번, 녹음 다시 설정 \(meetingRecordingRestarts)번), \(answers), 이어 붙인 말 \(bridged)초, 못 붙인 말 \(lost)초, 마이크 최대 소리 크기 \(level), 마지막 인식 오류: \(error). \(sound).")
    }

    private var engineNote: String {
        let counts = meetingListener.counts
        let level = sink.loudestLevel.map { "\(Int(($0 * 100).rounded()))%" } ?? "?"
        let heard = Int(counts.heardSeconds.rounded())
        let work = String(format: "%.1f", counts.workSeconds)
        let slowest = String(format: "%.1f", counts.slowestPiece)
        let format = sink.soundStats?.format ?? "?"
        return tr("Listening (app's own recognition): \(counts.pieces) pieces written down, \(counts.withText) with words, \(counts.letters) letters; \(counts.silent) silent pieces left out, \(counts.skipped) left out because writing fell behind, \(meetingListener.unusablePieces) unusable; \(heard) s of sound took \(work) s to write (slowest piece \(slowest) s); recording set up again \(meetingRecordingRestarts) times, loudest microphone level \(level), \(format).",
                  "듣기 진단(앱 내장 받아쓰기): 받아쓴 조각 \(counts.pieces)개, 그중 글이 나온 조각 \(counts.withText)개, 글자 \(counts.letters)자; 조용해서 건너뛴 조각 \(counts.silent)개, 처리가 밀려 건너뛴 조각 \(counts.skipped)개, 형식이 맞지 않은 소리 \(meetingListener.unusablePieces)개; 소리 \(heard)초를 받아쓰는 데 \(work)초 (가장 느린 조각 \(slowest)초); 녹음 다시 설정 \(meetingRecordingRestarts)번, 마이크 최대 소리 크기 \(level), \(format).")
    }

    /// For a note while the meeting runs: how loud the microphone was since the last look, and the last error
    func meetingQuietNote() -> String {
        let level = sink.takeRecentLevel().map { "\(Int(($0 * 100).rounded()))%" } ?? "?"
        return tr("microphone level \(level), last recognition error: \(meetingLastError ?? "-")",
                  "마이크 소리 크기 \(level), 마지막 인식 오류: \(meetingLastError ?? "-")")
    }

    /// Takes the recording down completely and starts over with a new engine
    private func rebuildEngine() {
        sink.dropHeld() // recorded with the old microphone format
        sink.expectBuffers()
        if audioEngine.isRunning { audioEngine.stop() }
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        tapFormat = nil
        audioEngine = AVAudioEngine()
        observeEngine()
    }

    // MARK: Settings

    /// Language for recognition and voice (used to be fixed to English – German was not understood).
    func setLanguage(_ code: String) {
        languageCode = code
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: code))
    }

    /// Set the exact system voice to use (from Settings); empty falls back to the best installed one
    func setVoice(id: String) {
        appleVoiceId = id
    }

    /// Installed voices for a language, best quality first – for the picker in Settings
    static func installedVoices(for code: String) -> [AVSpeechSynthesisVoice] {
        let prefix = String(code.prefix(2))
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
            .sorted { lhs, rhs in
                if lhs.quality != rhs.quality { return lhs.quality.rawValue > rhs.quality.rawValue }
                return lhs.name < rhs.name
            }
    }

    /// Speak one sample line so the user can hear the chosen voice in Settings
    func previewVoice(id: String, text: String) {
        stopSpeaking()
        try? AudioSessionManager.shared.configureForVoiceChat()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(identifier: id) ?? Self.chosenVoice(id: "", code: languageCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        dropBriefs()
        enqueueBrief(.iPhone(utterance), text: text)
        letGoAfterPreview()
    }

    /// The same with the app's own voice
    func previewNaturalVoice(text: String, voice: ReadingVoice) {
        stopSpeaking()
        dropBriefs()
        sayBriefly(text, pace: ReadingPace(voice: voice))
        letGoAfterPreview()
    }

    /// The sample ends → let go of the audio again (a car would go on showing a phone call)
    private func letGoAfterPreview() {
        Task { [weak self] in
            repeat { try? await Task.sleep(nanoseconds: 300_000_000) } while self?.isBriefSpeaking == true
            guard let self, self.listenMode == nil, !self.isSpeaking, !self.meetingMode, !self.readsBook, !self.audioEngine.isRunning else { return }
            AudioSessionManager.shared.deactivate()
        }
    }

    // MARK: The app's own voice

    /// - Parameter interpreting: also for the interpretation in a meeting, where the iPhone's voice begins sooner
    func configureNaturalVoice(on: Bool, interpreting: Bool) {
        if on, !naturalVoiceOn { naturalVoiceTold = false }
        if !on, naturalVoiceOn { naturalVoice.release() }
        naturalVoiceOn = on
        naturalVoiceInterprets = interpreting
    }

    /// Everything said while a book is read keeps to its speed: a question or notice at the usual one sounded suddenly fast
    var bookPace: ReadingPace?
    /// Answers during a reading: as fast as its explanations
    var bookAnswerPace: ReadingPace?
    /// Who says notices and questions outside a reading, and who answers (Settings)
    var noticeVoice: ReadingVoice = .woman { didSet { if noticeVoice != oldValue { forgetNotices() } } }
    var answerVoice: ReadingVoice = .woman

    /// While a book is read: one voice from beginning to end, even if it takes a little longer
    var readsBook = false {
        didSet {
            naturalVoice.staysLoaded = readsBook && speaksNaturally
            if readsBook, speaksNaturally { naturalVoice.prepare() }
            if !readsBook { moveModelsIn() }
        }
    }

    /// The user switched it on by hand: try again even if it failed before
    func retryNaturalVoice() { naturalVoice.retry() }

    /// The voice is in this app and works
    var naturalVoiceIsUsable: Bool { naturalVoice.isUsable }
    /// The last sentence: seconds of sound and seconds it took to make
    var naturalVoiceReport: (sound: TimeInterval, work: TimeInterval)? { naturalVoice.lastReport }

    /// Korean is what it was chosen for; with an ElevenLabs key that voice speaks
    private var speaksNaturally: Bool {
        naturalVoiceOn && elevenLabsClient == nil && languageCode.hasPrefix("ko") && naturalVoice.isUsable
    }

    private var naturalVoiceTold = false

    private func noteNaturalVoiceFailed() {
        guard !naturalVoiceTold else { return }
        naturalVoiceTold = true
        onVoiceNote?(tr("The new voice could not speak in time – the iPhone's voice goes on.", "새 목소리가 제때 나오지 않아 아이폰 목소리로 이어서 말해요. (\(naturalVoice.lastProblem.isEmpty ? "시간 초과" : naturalVoice.lastProblem))"))
    }

    private func observeNaturalVoice() {
        naturalVoice.onUnopened = { [weak self] in
            MainActor.assumeIsolated { self?.onModelUnopened?(.voice) }
        }
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.naturalVoice.releaseWhenShort() }
        }
        // A call or another app: nothing that was waiting may talk into it
        center.addObserver(forName: .audioInterruptionBegan, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.dropBriefs() }
        }
    }

    func configureElevenLabs(apiKey: String, voiceId: String) {
        elevenLabsClient = apiKey.isEmpty ? nil : ElevenLabsTTSClient(apiKey: apiKey)
        elevenLabsVoiceId = voiceId
    }

    func setPauseThreshold(_ threshold: TimeInterval) {
        pauseThreshold = threshold
    }

    func requestAuthorization() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        return speech == .authorized && mic
    }

    /// Allowed earlier: right after the start listening need not wait for the screen to ask
    var mayListen: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    // MARK: Answers while a book is read aloud

    /// Set while the user is asked something: the app's own recognition listens beside Apple's, which wrote down nothing from
    /// some distance on the user's iPhone. Whichever understands an answer first counts.
    var isAnswer: ((String) -> Bool)?

    /// The recognition's model is opened ahead of the first question
    func prepareAnswers() {
        guard usesMeetingEngine else { return }
        hearsTalk = false // the listener starts anew, and is asked for the whole talk again by the next step
        MeetingTranscriber.language = "ko" // a live translation may have left another one
        meetingListener.begin()
    }
    func endAnswers() {
        isAnswer = nil
        guard !meetingMode else { return }
        meetingListener.end()
    }

    /// After the listening has begun
    func hearAnswers() { if listenMode == .command, isAnswer != nil, usesMeetingEngine { meetingListener.startForAnswer() } }

    /// Something was said while a book is read; with what the app said itself lately
    var onReaderTalk: ((String, [String]) -> Void)?
    /// Somebody begins or stops speaking, before there are words
    var onReaderVoice: ((VoiceOnset.Event) -> Void)?
    func judgeVoice(meant: Bool) { meetingListener.judgeVoice(meant: meant) }
    private var hearsTalk = false
    /// Its own words arrive in the microphone's text a few seconds later
    private var recentlySaid: [String] = []
    private static let rememberedBriefs = 5
    private var lastBriefAt = Date.distantPast
    /// When something of the book was last heard
    var lastSaid: Date { isBriefSpeaking ? Date() : max(lastBriefAt, lastBriefEnd) }

    var quietFor: TimeInterval { Date().timeIntervalSince(lastSaid) }
    private var lastBriefEnd = Date.distantPast
    /// Looked at four times a second while a book is read
    func noteBriefs() { if isBriefSpeaking { lastBriefEnd = Date() } }

    /// Switched on, but nothing arrives, or nothing but zeros: iOS may keep the recording "running" after another app had the microphone
    private(set) var readerIsDeaf = false
    private var zerosSince: Date?
    private static let deafAfter: TimeInterval = 4
    private static let zerosAfter: TimeInterval = 8
    /// Once a second
    func checkReader(at now: Date = Date()) {
        guard hearsReader, tapInstalled else {
            (readerIsDeaf, zerosSince) = (false, nil)
            return
        }
        let silentFor = sink.secondsSinceLastBuffer ?? 0
        if let level = sink.takeRecentLevel() { zerosSince = level > 0 ? nil : zerosSince ?? now }
        readerIsDeaf = silentFor > Self.deafAfter || zerosSince.map { now.timeIntervalSince($0) > Self.zerosAfter } ?? false
    }

    /// Everything about the recording anew. In front the sound is set up again, too; behind a locked screen iOS would refuse that
    func restartReader(inFront: Bool) -> Bool {
        zerosSince = nil
        guard inFront else {
            stopListening()
            rebuildEngine()
            return keepHearingReader()
        }
        let audio = AudioSessionManager.shared
        stopListening()
        rebuildEngine()
        audio.deactivate(keepsSession: audio.holdsMusic)
        return hearReader()
    }

    /// Asked again and again while a book is read and nothing else listens
    func hearTalk() {
        guard !hearsTalk, !meetingMode, listenMode == nil, hearsReader, usesMeetingEngine else { return }
        hearsTalk = true
        meetingListener.startForAnswer(talk: true)
    }

    /// The iPhone's microphone records and goes on doing so behind a locked screen
    var hearsReader: Bool { AudioSessionManager.shared.hearsReader && audioEngine.isRunning }

    /// Not what was asked for, but what is: the recording runs, and somebody makes use of it
    var hearing: Hearing {
        let runs = audioEngine.isRunning && tapInstalled
        switch listenMode {
        case .meeting: return runs ? .meeting : .resting
        case .command: return runs ? .command : .starting
        case .standby: return runs ? .wakeWord : .off
        default: return runs && hearsTalk ? .reading(needsName: false) : .off
        }
    }

    /// Only possible while this app is in front. false: it can speak, but hears nothing
    func hearReader() -> Bool {
        stopListening()
        if hearsReader { return true }
        let audio = AudioSessionManager.shared
        rebuildEngine()
        audio.deactivate(keepsSession: audio.holdsMusic)
        audio.hearReader()
        do {
            try ensureEngineRunning()
            return true
        } catch {
            print("[Audio] No microphone for the reading: \(error)")
            return false
        }
    }

    /// Asked again and again: a recording that was stopped by a call or another device is started again
    func keepHearingReader() -> Bool {
        guard AudioSessionManager.shared.hearsReader else { return false }
        if audioEngine.isRunning { return true }
        guard AudioSessionManager.shared.holdsSound else { return false }
        return (try? ensureEngineRunning()) != nil
    }

    // MARK: Listening (Apple speech recognition, on-device when possible)

    /// Waits for the wake word. Without the wake word setting, it just stops.
    func enterStandby() {
        guard wakeWordEnabled || meetingMode, !isSpeaking else {
            stopListening()
            return
        }
        do {
            try startListening(mode: meetingMode ? .meeting : .standby)
            if meetingMode { noteMeetingRoute() }
        } catch {
            if meetingMode {
                meetingStartFailures += 1
                if meetingStartFailures % meetingFailureNoteEvery == 1 {
                    onVoiceNote?(tr("Meeting microphone did not start (try \(meetingStartFailures)): \(error.localizedDescription) – trying again",
                                    "회의듣기 마이크가 켜지지 않았어요 (\(meetingStartFailures)번째): \(error.localizedDescription) – 다시 시도해요"))
                }
            }
            scheduleStandbyRestart()
        }
    }

    /// Written once per meeting: proof of which microphone listens and where the notes are spoken
    private func noteMeetingRoute() {
        meetingStartFailures = 0
        guard !meetingRouteNoted else { return }
        meetingRouteNoted = true
        let route = AVAudioSession.sharedInstance().currentRoute
        let input = route.inputs.map(\.portName).joined(separator: ", ")
        // With its kind: a loudspeaker and earphones are both "Bluetooth" to the iPhone, the name alone does not tell
        let output = route.outputs.map { "\($0.portName) (\($0.portType.rawValue))" }.joined(separator: ", ")
        onVoiceNote?(tr("Meeting: listening with \(input.isEmpty ? "–" : input), speaking on \(output.isEmpty ? "–" : output)",
                        "회의듣기: 듣는 마이크 \(input.isEmpty ? "–" : input), 소리 나는 곳 \(output.isEmpty ? "–" : output)"))
    }

    /// - Parameter noSpeechTimeout: If no word comes within this time, listening ends (e.g. after an answer).
    /// - Parameter prefix: Words already heard (after cutting in) – the command continues from them.
    func startListening(mode: ListenMode = .command, noSpeechTimeout: TimeInterval? = nil, prefix: String = "") throws {
        if isSpeaking { stopSpeaking() }
        stopBargeListening()
        stopListening()
        if mode == .meeting, usesMeetingEngine {
            // No recognition of Apple's: the recording goes to the app's own, piece by piece, for as long as the
            // listening runs. Nothing ends by itself here, so nothing has to be restarted
            try ensureEngineRunning()
            generation += 1
            pauseHandled = false
            viaWakeWord = false
            transcribedText = ""
            segmenter.reset()
            meetingRecognitions += 1
            meetingLastResult = Date()
            standbyRetries = 0
            routeRestarts = 0
            commandWait = nil
            commandPrefix = ""
            listenMode = .meeting
            meetingListener.start()
            if !engineNoted {
                engineNoted = true
                onVoiceNote?(tr("Writing down with the app's own recognition (on this iPhone, nothing is sent anywhere).",
                                "앱 내장 받아쓰기로 받아써요 (이 아이폰 안에서만 처리하고 어디로도 보내지 않아요)."))
            }
            return
        }

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            throw SpeechError.recognizerUnavailable(languageCode)
        }
        try ensureEngineRunning()
        // Loaded while the user speaks, the answer begins sooner; after the microphone, which must not wait for it
        if mode == .command, speaksNaturally { naturalVoice.prepare() }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.contextualStrings = WakeWord.contextualStrings + MetaCall.hints
        if mode == .meeting, !recovery.plain {
            // Long free speech with technical words instead of short commands. If a recognition set up like this
            // stays without words, the meeting goes on with the plain settings above (`MeetingRecovery`)
            request.taskHint = .dictation
            request.contextualStrings = MeetingVocabulary.hints(with: WakeWord.contextualStrings)
        }
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true // Privacy: speech does not leave the iPhone
        } else if mode == .meeting {
            // Never a meeting on Apple's servers (the user's decision)
            throw SpeechError.recognizerUnavailable(languageCode)
        }
        recognitionRequest = request
        // The meeting gets what was said while no recognition was running; a command starts with fresh ears
        sink.set(request, replayHeld: mode == .meeting, sound: mode == .meeting ? meetingSound : nil)

        generation += 1
        let session = generation
        pauseHandled = false
        viaWakeWord = false
        transcribedText = ""
        segmenter.reset()
        if mode == .meeting {
            meetingRecognitions += 1
            meetingLastResult = Date()
        }
        listenMode = mode
        routeRestarts = 0
        if mode == .command { hearAnswers() } // also when Apple's recognition gave up and starts again
        commandWait = noSpeechTimeout.map { ListeningWait($0) }
        commandOpened = true
        mayHearEnding = nil
        commandPrefix = mode == .command ? prefix.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        spokenCommand = SpokenCommand(prefix: commandPrefix)

        if !commandPrefix.isEmpty {
            // The sentence has already begun – if nothing more follows, it is sent after the usual pause
            transcribedText = commandPrefix
            resetSilenceTimer()
        } else if mode == .standby {
            let interval = request.requiresOnDeviceRecognition ? onDeviceStandbyRefreshInterval : standbyRefreshInterval
            standbyRefreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.generation == session, self.listenMode == .standby else { return }
                    self.enterStandby()
                }
            }
        } else if let noSpeechTimeout {
            startNoSpeechTimer(noSpeechTimeout, session: session)
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            let failure = error?.localizedDescription
            Task { @MainActor [weak self] in
                guard let self, self.generation == session, self.listenMode != nil else { return }
                if self.listenMode == .meeting {
                    self.meetingCallbacks += 1
                    if let failure { self.meetingLastError = failure }
                }
                if let text { self.handleTranscript(text, isFinal: isFinal) }
                // A final result has already started the next recognition – the error belongs to the old one
                guard self.generation == session else { return }
                if failed && !self.pauseHandled { self.handleRecognitionEnd() }
            }
        }
    }

    func stopListening() {
        generation += 1 // discard in-flight callbacks
        isReopening = false
        silenceTimer?.invalidate()
        silenceTimer = nil
        noSpeechTimer?.invalidate()
        noSpeechTimer = nil
        standbyRefreshTimer?.invalidate()
        standbyRefreshTimer = nil
        if bargeRequest == nil { sink.set(nil) } // recording continues but no longer goes to any recognition
        hearsTalk = false
        meetingListener.pause() // what the meeting's own recognition heard so far is still written down
        commandPrefix = ""
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        listenMode = nil
        transcribedText = ""
    }

    // MARK: Recording (runs continuously while listening)

    /// Start recording if it isn't running yet – with the format of the active route
    /// (iPhone 48 kHz, glasses/HFP 8–16 kHz).
    private func ensureEngineRunning() throws {
        try AudioSessionManager.shared.configureForVoiceChat()
        // The microphone changed under the recording (glasses ↔ iPhone, e.g. when a meeting starts)
        if tapInstalled, let tapFormat, audioEngine.inputNode.outputFormat(forBus: 0) != tapFormat {
            rebuildEngine()
        }
        if !tapInstalled {
            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else {
                rebuildEngine() // the next try starts clean
                throw SpeechError.inputNotReady
            }
            // format nil = whatever the microphone delivers right now; a stated format that no longer fits crashes
            inputNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { [sink, meetingListener] buffer, _ in
                sink.append(buffer)
                meetingListener.append(buffer)
            }
            tapInstalled = true
            tapFormat = format
        }
        if !audioEngine.isRunning {
            audioEngine.prepare()
            do {
                try audioEngine.start()
            } catch {
                rebuildEngine() // the next try starts clean
                throw error
            }
        }
    }

    /// Before a route or video opens: record with the iPhone's own microphone, beside the other app's sound
    func recordBesideOtherApp() throws {
        stopListening()
        AudioSessionManager.shared.beside = true
        rebuildEngine()
        do { try ensureEngineRunning() } catch {
            AudioSessionManager.shared.beside = false
            throw error
        }
    }

    /// Release the microphone completely (no wake word, app disconnected) – the orange dot disappears too
    func releaseMicrophone() {
        stopListening()
        rebuildEngine()
    }

    /// Route or format changed – set up recording again and continue where we left off
    private func engineConfigurationChanged() {
        let mode = listenMode
        rebuildEngine()
        switch mode {
        case .standby, .meeting: enterStandby()
        case .command:
            if pauseHandled { handleRecognitionEnd() } else {
                let attempt = routeRestarts + 1
                if attempt <= maxRouteRestarts { commandWait?.moved() }
                let (heard, wait) = (transcribedText, commandWait)
                // It keeps changing: a breath in between instead of restarting without end
                if attempt > maxRouteRestarts, heard.isEmpty {
                    stopListening()
                    reopenSoon(heard: heard, wait: wait, attempt: attempt)
                } else {
                    resumeCommand(heard: heard, wait: wait, attempt: attempt)
                }
            }
        case nil:
            // Beside another app the recording has to stay on: iOS lets no app switch it on from the background
            if AudioSessionManager.shared.beside { try? ensureEngineRunning() }
            // The answer is being spoken: go on listening for the user cutting in
            guard isSpeaking, bargeRequest != nil, bargeRestarts < maxRouteRestarts else { return }
            bargeRestarts += 1
            stopBargeListening()
            startBargeListening()
        }
    }

    /// Waits for a command. A microphone that is not ready yet (Siri is just letting go of it, the glasses are still
    /// connecting) is tried again instead of ending the listening at once.
    func openCommand(wait seconds: TimeInterval) throws {
        do {
            try startListening(mode: .command, noSpeechTimeout: seconds)
        } catch let error as SpeechError {
            if case .recognizerUnavailable = error { throw error }
            openLater(seconds)
        } catch {
            openLater(seconds)
        }
    }

    private func openLater(_ seconds: TimeInterval) {
        commandOpened = false
        reopenSoon(heard: "", wait: ListeningWait(seconds), attempt: 1)
    }

    /// The sound has arrived on the device it belongs on: the waiting time counts from now
    func restartWait() {
        guard isTakingCommand, transcribedText.isEmpty, var wait = commandWait else { return }
        wait.restart()
        commandWait = wait
        if listenMode == .command { startNoSpeechTimer(wait.left(), session: generation) }
    }

    /// Go on listening with the words heard so far – the sound moved to another device, or the recognition gave up.
    /// Without a word yet only the waiting time decides when it is over, not the number of tries.
    private func resumeCommand(heard: String, wait: ListeningWait?, attempt: Int) {
        guard heard.isEmpty ? wait?.goesOn() == true : attempt <= maxRouteRestarts else {
            stopListening()
            // What was said is never thrown away: it is sent as it is
            if heard.isEmpty { endWait(wait) } else { onSpeechPause?(heard) }
            return
        }
        do {
            try startListening(mode: .command, noSpeechTimeout: heard.isEmpty ? wait?.left() : nil, prefix: heard)
            commandWait = wait
            commandOpened = true
            routeRestarts = attempt
        } catch {
            // The new microphone needs a moment
            if heard.isEmpty, !commandOpened, let wait, wait.waited() > ListeningWait.microphoneOpensWithin {
                stopListening()
                onVoiceNote?(tr("The microphone did not open: \(error.localizedDescription)", "마이크가 열리지 않았어요: \(error.localizedDescription)"))
                onListeningStopped?(nil)
                return
            }
            reopenSoon(heard: heard, wait: wait, attempt: attempt + 1)
        }
    }

    private func reopenSoon(heard: String, wait: ListeningWait?, attempt: Int) {
        isReopening = true
        commandWait = wait
        let session = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + (heard.isEmpty && !commandOpened ? firstOpenDelay : routeRestartDelay)) { [weak self] in
            guard let self, self.generation == session, self.listenMode == nil, !self.isSpeaking else { return }
            self.resumeCommand(heard: heard, wait: self.commandWait, attempt: attempt)
        }
    }

    /// Nobody said a word. Ended clearly before the time was up: written down, so that it does not go unnoticed
    private func endWait(_ wait: ListeningWait?) {
        if let wait, wait.waited() < wait.length - ListeningWait.afterMove {
            onVoiceNote?(tr("Listening ended after \(Int(wait.waited())) of \(Int(wait.length)) seconds.",
                            "\(Int(wait.length))초를 기다려야 하는데 \(Int(wait.waited()))초 만에 듣기가 끝났어요."))
        }
        onListeningStopped?(nil)
    }

    /// Until its end the app waits for the first word, also when a recognition gives up earlier
    private var commandWait: ListeningWait?
    /// The microphone was open at least once in this wait
    private var commandOpened = false
    private var spokenCommand = SpokenCommand()

    /// The recognition ended by itself in the middle of a question or while waiting for one: go on listening
    private func continueCommand() {
        let heard = transcribedText
        guard heard.isEmpty else {
            // New words since the last start: that was real speech, not a recognition failing again and again
            resumeCommand(heard: heard, wait: nil, attempt: heard == commandPrefix ? routeRestarts + 1 : 1)
            return
        }
        let wait = commandWait
        stopListening()
        guard let wait, wait.goesOn() else {
            endWait(wait)
            return
        }
        reopenSoon(heard: "", wait: wait, attempt: 1)
    }
    private var routeRestarts = 0
    private var bargeRestarts = 0
    private let maxRouteRestarts = 4
    private let routeRestartDelay: TimeInterval = 0.4
    /// Siri or the Claude app still has the sound: tried again soon, so that listening begins the moment it is free
    private let firstOpenDelay: TimeInterval = 0.1

    private func handleTranscript(_ text: String, isFinal: Bool) {
        switch listenMode {
        case .standby:
            standbyRetries = 0
            // Nothing is shown in standby – only listening for the wake word
            guard let command = WakeWord.command(in: text) else { return }
            listenMode = .command
            viaWakeWord = true
            standbyRefreshTimer?.invalidate()
            standbyRefreshTimer = nil
            Chime.shared.play()
            onWakeWord?()
            transcribedText = command
            if command.isEmpty {
                commandWait = ListeningWait(ListeningWait.standard)
                startNoSpeechTimer(ListeningWait.standard, session: generation)
            } else {
                resetSilenceTimer()
            }
        case .command:
            // Not after the user's pause: Meta AI hears nothing before the microphone is free
            if MetaCall.isHeard(in: text) {
                giveWayToMeta()
                return
            }
            let command = withoutEnding(viaWakeWord ? (WakeWord.command(in: text) ?? text) : text)
            let heard = awaited?.withoutQuestion(command) ?? command
            let onlyOwn = mayHearEnding == true || heard != command
            let hadWords = !transcribedText.isEmpty
            if heard.isEmpty, !text.isEmpty, onlyOwn, commandPrefix.isEmpty {
                // Only the app's own last words so far: nobody has said anything yet, the waiting time goes on
                spokenCommand = SpokenCommand()
                if hadWords {
                    silenceTimer?.invalidate()
                    silenceTimer = nil
                    if let commandWait { startNoSpeechTimer(max(commandWait.left(), 0), session: generation) }
                }
            } else {
                spokenCommand.update(heard)
            }
            transcribedText = spokenCommand.text
            // Nothing but the wake word, or an empty result, is not a word yet: the waiting time goes on
            if !transcribedText.isEmpty {
                noSpeechTimer?.invalidate()
                noSpeechTimer = nil
            }
            if isFinal {
                // The recognition may close a sentence at the first short pause – the user still gets the full one
                if hadWords || !transcribedText.isEmpty, spokenCommand.quiet() >= pauseThreshold || awaited?.isClearYes(transcribedText) == true { handlePause() } else { continueCommand() }
                return
            }
            guard !transcribedText.isEmpty else { return }
            resetSilenceTimer()
        case .meeting:
            meetingLastResult = Date()
            transcribedText = text
            // Nobody spoke and the recognition ended: the next one starts with a growing pause (the recording in
            // between is kept) – started at once every time, an endless silence would keep the iPhone busy
            if isFinal, text.isEmpty {
                carryUnanswered()
                handOver(segmenter.finish())
                if listenMode == .meeting { scheduleStandbyRestart() }
                return
            }
            if !text.isEmpty {
                standbyRetries = 0
                meetingTextResults += 1
                noteSoundWorks()
                meetingLoudCarried = 0
                recovery.heardText()
                sink.heardText()
            }
            // Complete sentences go out right away, without waiting for the speaker to pause
            let pieces = text.isEmpty ? [] : segmenter.update(text)
            // A final result ends this recognition, also an empty one (nobody spoke): without a new recognition
            // the app would show "listening" and hear nothing from here on
            if isFinal || text.count >= meetingHardRestartChars {
                finishMeetingSegment(first: pieces)
                return
            }
            guard !text.isEmpty else { return }
            handOver(pieces)
            // The handler may have started a command – then this is no longer the meeting transcript
            guard listenMode == .meeting else { return }
            resetSilenceTimer()
        case nil:
            break
        }
    }

    /// Pieces of the meeting go to the aide – unless one of them started a command (wake word)
    private func handOver(_ pieces: [String]) {
        pieces.forEach { piece in
            guard listenMode == .meeting || listenMode == nil, !piece.isEmpty else { return }
            onMeetingSegment?(piece)
        }
    }

    /// A short pause in the meeting: hand over the rest; recognition keeps running so no word is lost
    private func handleMeetingPause() {
        guard listenMode == .meeting else { return }
        guard transcribedText.count < meetingRestartChars else {
            finishMeetingSegment()
            return
        }
        handOver(segmenter.pause())
    }

    /// Hand over what was heard and start a fresh recognition right away
    private func finishMeetingSegment(first: [String] = []) {
        guard listenMode == .meeting else { return }
        let pieces = first + segmenter.finish()
        stopListening()
        handOver(pieces)
        // The handler may have started a command or speech – only then don't resume
        if listenMode == nil, !isSpeaking { enterStandby() }
    }

    /// Recognition ended (error, silence, Apple's time limit)
    private func handleRecognitionEnd() {
        if listenMode == .standby {
            scheduleStandbyRestart()
            return
        }
        if listenMode == .meeting {
            carryUnanswered()
            handOver(segmenter.finish())
            if listenMode == .meeting { scheduleStandbyRestart() }
            return
        }
        if pauseHandled { stopListening() } else { continueCommand() }
    }

    /// Restart standby with a growing pause if recognition fails repeatedly
    private func scheduleStandbyRestart() {
        stopListening()
        standbyRetries += 1
        // In a meeting a recognition ends all the time (nobody spoke for a moment): go on at once
        let quick = meetingMode && standbyRetries <= meetingQuickRestarts
        let delay = quick ? meetingQuickRestartDelay : min(0.3 * Double(standbyRetries), 5.0)
        // Only the restart asked for last counts – several waiting at once would multiply with every failure
        restartToken += 1
        let token = restartToken
        isRestartPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, token == self.restartToken else { return }
            self.isRestartPending = false
            guard self.listenMode == nil, !self.isSpeaking, self.wakeWordEnabled || self.meetingMode else { return }
            self.enterStandby()
        }
    }

    // MARK: Meeting: keeping the listening alive

    /// No result for a while although a recognition is running: start a fresh one. In silence this costs nothing
    /// (the recording in between is kept); a recognition that got stuck would otherwise stay deaf for good
    /// The same when somebody is talking and no word comes back: then with the plain settings, then with a fresh
    /// recording (`MeetingRecovery`). What the deaf recognition received is given to the next one.
    @discardableResult
    func refreshMeetingIfStale() -> MeetingRecovery.Step {
        // The app's own recognition never ends by itself and has no settings to fall back to
        guard listenMode == .meeting, !usesMeetingEngine else { return .wait }
        let step = recovery.check(loudSeconds: meetingLoudCarried + sink.loudUnansweredSeconds,
                                  secondsSinceResult: Date().timeIntervalSince(meetingLastResult))
        if step == .wait { return step }
        meetingLoudCarried = 0
        meetingStaleRestarts += 1
        sink.keepUnanswered()
        if step == .nextSound {
            switchMeetingSound()
        } else if step == .restartPlain, !selfTestDone {
            handOver(segmenter.finish())
            runSelfTest()
        } else {
            finishMeetingSegment()
        }
        return step
    }

    /// Starting the meeting's listening failed the last time it was tried
    var meetingStartFailing: Bool { meetingStartFailures > 0 }

    /// Speech is transcribed on the iPhone itself, nothing goes to Apple's servers
    var transcribesOnDevice: Bool { speechRecognizer?.supportsOnDeviceRecognition == true }

    /// A meeting can be written down without anything leaving the iPhone
    var canHearMeetings: Bool { usesMeetingEngine || transcribesOnDevice }

    /// Seconds since the microphone delivered sound for the last time (nil: never in this recording)
    var microphoneSilentFor: TimeInterval? { sink.secondsSinceLastBuffer }

    /// The recording stopped under a running meeting (iOS took the microphone away without a word): set it up again
    func restartMeetingRecording() {
        guard meetingMode, !isSpeaking else { return }
        meetingRecordingRestarts += 1
        stopListening()
        rebuildEngine()
        // A recognizer that stopped answering is replaced as well – a new one costs nothing
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: languageCode))
        enterStandby()
    }

    private func startNoSpeechTimer(_ timeout: TimeInterval, session: Int) {
        noSpeechTimer?.invalidate()
        noSpeechTimer = Timer.scheduledTimer(withTimeInterval: timeout, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == session, self.transcribedText.isEmpty else { return }
                self.stopListening()
                self.onListeningStopped?(nil)
            }
        }
    }

    private static let shortestPause: TimeInterval = 0.05

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        let session = generation
        var interval = listenMode == .meeting ? meetingPause : max(pauseThreshold, patientPause ?? 0)
        if listenMode == .command, let quick = awaited?.pause(after: transcribedText) ?? quickPause?(transcribedText), quick < interval {
            // The same words reported again do not make it longer
            interval = max(Self.shortestPause, quick - spokenCommand.quiet())
        }
        silenceTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.generation == session else { return }
                if self.listenMode == .meeting { self.handleMeetingPause() } else { self.handlePause() }
            }
        }
    }

    /// Meta AI was called. No tone and no words: the user is already talking to someone else
    private func giveWayToMeta() {
        stopListening()
        stopSpeaking()
        onMetaCalled?()
    }

    /// Pause or final result – passed on only ONCE per utterance (used to be doubled at times).
    private func handlePause() {
        guard !pauseHandled, listenMode == .command else { return }
        let text = transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        pauseHandled = true
        lastWordAt = Date().addingTimeInterval(-spokenCommand.quiet())
        stopListening()
        onSpeechPause?(text)
    }

    // MARK: Speaking

    /// Local speech output: ElevenLabs (if key set), otherwise the free iPhone voice.
    func speak(_ text: String) {
        // The app's own voice makes sentence by sentence: the first one is heard while the next is being made
        if speaksNaturally, !KoreanReading.pieces(text).isEmpty {
            beginStream()
            streamSay(text)
            endStream()
            return
        }
        stopSpeaking()
        isSpeaking = true
        noteSpoken(text)
        unspoken = [text]
        startBargeListening()
        if let client = elevenLabsClient {
            Task {
                do {
                    let audio = try await client.synthesize(text: text, voiceId: elevenLabsVoiceId)
                    guard isSpeaking else { return }
                    AudioDataPlayer.shared.play(data: audio) { [weak self] in self?.finishSpeaking() }
                } catch {
                    guard isSpeaking else { return }
                    speakWithApple(text)
                }
            }
        } else {
            speakWithApple(text)
        }
    }

    /// Play voice audio (MP3) that arrived inside the PC's reply.
    func playAudioData(_ data: Data) {
        stopSpeaking()
        isSpeaking = true
        AudioDataPlayer.shared.play(data: data) { [weak self] in self?.finishSpeaking() }
    }

    /// Play audio generated by the PC (channel mode, with token header).
    func playRemoteAudio(request: URLRequest, fallbackText: String) {
        stopSpeaking()
        isSpeaking = true
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                guard isSpeaking else { return }
                AudioDataPlayer.shared.play(data: data) { [weak self] in self?.finishSpeaking() }
            } catch {
                print("[Speech] Audio from the PC could not be played (\(error.localizedDescription)) – iPhone voice")
                onVoiceNote?("Voice audio from the PC failed (\(error.localizedDescription)) – using the iPhone voice")
                guard isSpeaking else { return }
                speakWithApple(fallbackText)
            }
        }
    }

    /// A sentence of the app's own voice that is made before its turn comes
    private final class Ahead {
        var job: NaturalVoice.Job?
        var made = false
        var wave: Data?
        var then: ((Data?) -> Void)?
    }
    /// The same words sound different at another speed
    private struct AheadKey: Hashable {
        let text: String
        let pace: ReadingPace?
    }
    private var ahead: [AheadKey: Ahead] = [:]

    /// Another reading speed: what was made ahead for the old one is not used any more
    func forgetPrepared(except paces: Set<ReadingPace>) {
        ahead.filter { $0.key.pace.map { !paces.contains($0) } ?? false }.forEach { key, entry in
            entry.job?.cancel()
            ahead[key] = nil
        }
    }

    /// Made ahead in the other voice
    private func forgetNotices() {
        ahead.filter { $0.key.pace == nil }.forEach { key, entry in
            entry.job?.cancel()
            ahead[key] = nil
        }
    }

    /// Will be said soon: made now, while something else is still being heard, so that there is no hole before it
    /// - Parameter pace: how the book is read; nil = a notice, always at the voice's own speed
    func prepareToSay(_ text: String, pace: ReadingPace? = nil) {
        let pace = pace ?? (readsBook ? bookPace : nil)
        let key = AheadKey(text: text, pace: pace)
        guard speaksNaturally, ahead[key] == nil, !KoreanReading.pieces(text).isEmpty else { return }
        let entry = Ahead()
        ahead[key] = entry
        entry.job = naturalVoice.make(text, speed: pace?.rate ?? 1, rest: pace?.rest, voice: (pace?.voice ?? noticeVoice).rawValue, ahead: true) { wave in
            MainActor.assumeIsolated {
                entry.made = true
                entry.wave = wave
                entry.then?(wave)
            }
        }
    }

    /// Its sound is there, or it will not come from the app's own voice anyway
    func isPrepared(_ text: String, pace: ReadingPace?) -> Bool {
        guard speaksNaturally else { return true }
        return ahead[AheadKey(text: text, pace: pace)]?.made == true
    }

    /// Seconds of work for one second of sound, measured with the last sentence
    var voiceWork: Double? { naturalVoice.lastReport.flatMap { $0.sound > 0 ? $0.work / $0.sound : nil } }

    /// The sound of the last notice; nil when the iPhone's voice said it
    private(set) var lastWave: Data?
    /// The iPhone's voice as it is chosen
    var spareVoice: AVSpeechSynthesisVoice? { Self.chosenVoice(id: appleVoiceId, code: languageCode) }

    /// A word or two right now on the iPhone voice (countdown) – does not touch the speaking state
    /// - Parameter brisk: a little faster than usual - an interpretation has to keep up with the speaker
    /// - Parameter urgent: has to come this very moment (countdown before a photo) - always the iPhone's voice
    func sayBriefly(_ text: String, brisk: Bool = false, urgent: Bool = false, patient: Bool = false, pace: ReadingPace? = nil) {
        let pace = pace ?? (readsBook && !brisk && !urgent ? bookPace : nil)
        lastWave = nil
        briefVoice = OwnVoice()
        briefVoice.say(echoes(of: text))
        lastBrief = text
        lastBriefAt = Date()
        recentlySaid = Array((recentlySaid + [text]).suffix(Self.rememberedBriefs))
        try? AudioSessionManager.shared.configureForVoiceChat()
        guard speaksNaturally, !urgent, !brisk || naturalVoiceInterprets, !KoreanReading.pieces(text).isEmpty else {
            enqueueBrief(.iPhone(briefUtterance(text, brisk: brisk, pace: pace)), text: text)
            return
        }
        let id = UUID()
        if !brisk, let ready = ahead.removeValue(forKey: AheadKey(text: text, pace: pace)), let job = ready.job {
            briefJobs[id] = job
            job.hurry()
            guard !ready.made else {
                briefMade(id, wave: ready.wave, text: text, brisk: false, pace: pace)
                return
            }
            ready.then = { [weak self] wave in self?.briefMade(id, wave: wave, text: text, brisk: false, pace: pace) }
        } else {
            briefJobs[id] = naturalVoice.make(text, speed: brisk ? Self.briskRate : pace?.rate ?? 1, rest: pace?.rest, voice: (pace?.voice ?? noticeVoice).rawValue) { [weak self] wave in
                MainActor.assumeIsolated { self?.briefMade(id, wave: wave, text: text, brisk: brisk, pace: pace) }
            }
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((patient || self?.readsBook == true ? Self.readingPatience : Self.naturalVoicePatience) * 1_000_000_000))
            guard let self, let job = self.briefJobs[id] else { return }
            job.cancel()
            self.briefMade(id, wave: nil, text: text, brisk: brisk, pace: pace)
        }
    }

    private func briefMade(_ id: UUID, wave: Data?, text: String, brisk: Bool, pace: ReadingPace?) {
        guard briefJobs[id] != nil else { return }
        // Once more after a moment: memory that was short is often free again by then
        if wave == nil, readsBook, speaksNaturally, !retried.contains(id) {
            retried.insert(id)
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: Self.retryPause)
                guard let self, self.briefJobs[id] != nil else { return }
                self.briefJobs[id] = self.naturalVoice.make(text, speed: brisk ? Self.briskRate : pace?.rate ?? 1, rest: pace?.rest, voice: (pace?.voice ?? noticeVoice).rawValue) { [weak self] wave in
                    MainActor.assumeIsolated { self?.briefMade(id, wave: wave, text: text, brisk: brisk, pace: pace) }
                }
            }
            return
        }
        retried.remove(id)
        briefJobs[id] = nil
        if wave == nil { noteNaturalVoiceFailed() }
        lastWave = wave
        // While it was being made the sound may have gone to a call or been given back, or an answer has begun
        // (or, in a meeting, the user has begun to give a command)
        guard AudioSessionManager.shared.holdsSound, !isSpeaking, !(meetingMode && isTakingCommand) else { return }
        enqueueBrief(wave.map { .sound($0) } ?? .iPhone(briefUtterance(text, brisk: brisk, pace: pace)), text: text)
    }

    private func briefUtterance(_ text: String, brisk: Bool, pace: ReadingPace?) -> AVSpeechUtterance {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.chosenVoice(id: appleVoiceId, code: languageCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * (brisk ? Self.briskRate : pace?.appleFactor ?? 1)
        return utterance
    }

    /// Short notices of both voices, one after the other
    private enum Brief {
        case iPhone(AVSpeechUtterance)
        case sound(Data)
    }

    private var briefQueue: [(sound: Brief, text: String)] = []
    /// What is being said right now: with several notices in a row not the newest one
    private var playingText = ""
    private var briefJobs: [UUID: NaturalVoice.Job] = [:]
    private var retried: Set<UUID> = []
    private static let retryPause: UInt64 = 1_000_000_000
    private var briefPlaying = false
    private var briefUtteranceId: ObjectIdentifier?
    private var briefToken = 0
    private let briefPlayer = AudioDataPlayer()
    /// iOS did not let the last notice be heard: a sentence of a book must not count as read
    var briefWasLost = false
    /// The iPhone's voice takes over when the app's own has not made a sentence after this long
    private static let naturalVoicePatience: TimeInterval = 5
    /// A book is not suddenly read on by another voice because one long sentence took longer to make.
    /// At most the sentence that is just being made is in front of it (`NaturalVoice.Job.hurry`)
    private static let readingPatience: TimeInterval = 30
    /// No notice lasts this long: whatever never reported its end must not hold up the next one
    private static let longestBrief: TimeInterval = 60
    /// Syllables a second at half the speed, with a margin: a long sentence of a book was cut off after a minute
    private static let slowestSyllables = 1.8
    static func longest(_ text: String) -> TimeInterval { max(longestBrief, Double(text.count) / slowestSyllables) }

    private func enqueueBrief(_ brief: Brief, text: String) {
        briefQueue.append((brief, text))
        pumpBriefs()
    }

    private func pumpBriefs() {
        if briefPlaying, !briefsHeld, briefUtteranceId == nil, case .sound(let wave)? = briefQueue.first?.sound { briefPlayer.lineUp(wave) }
        guard !briefPlaying, !briefQueue.isEmpty, !briefsHeld else { return }
        briefPlaying = true
        briefToken += 1
        let token = briefToken
        let next = briefQueue.removeFirst()
        playingText = next.text
        switch next.sound {
        case .iPhone(let utterance):
            briefUtteranceId = ObjectIdentifier(utterance)
            briefSynthesizer.speak(utterance)
        case .sound(let wave):
            briefPlayer.play(data: wave) { [weak self] in
                guard let self else { return }
                if self.briefPlayer.failed, self.briefToken == token { self.briefWasLost = true }
                self.briefEnded(token)
            }
        }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.longest(next.text) * 1_000_000_000))
            guard let self, self.briefPlaying, self.briefToken == token else { return }
            self.stopBrief()
            self.pumpBriefs()
        }
    }

    private func briefEnded(_ token: Int) {
        guard briefPlaying, briefToken == token else { return }
        noteSpokenToTheEnd(playingText)
        lastBriefEnd = Date()
        briefPlaying = false
        briefUtteranceId = nil
        pumpBriefs()
    }

    private var briefsHeld = false

    /// The user begins to speak: the sentence stops where it is, and goes on there when nothing was meant for the app
    func holdBriefs() {
        guard !briefsHeld else { return }
        briefsHeld = true
        if briefUtteranceId != nil { briefSynthesizer.pauseSpeaking(at: .immediate) } else { briefPlayer.hold() }
    }

    func releaseBriefs() {
        guard briefsHeld else { return }
        briefsHeld = false
        if briefUtteranceId != nil { briefSynthesizer.continueSpeaking() } else { briefPlayer.goOn() }
        pumpBriefs()
    }

    private func stopBrief() {
        briefsHeld = false
        briefPlaying = false
        briefUtteranceId = nil
        briefPlayer.stop()
        briefSynthesizer.stopSpeaking(at: .immediate)
    }

    /// Nothing that waits is said any more
    func dropBriefs() {
        briefJobs.values.forEach { $0.cancel() }
        briefJobs.removeAll()
        retried.removeAll()
        ahead.values.forEach { $0.job?.cancel() }
        ahead.removeAll()
        briefQueue.removeAll()
        stopBrief()
    }

    private static let briskRate: Float = 1.12

    /// A notice is being said or is about to be (one that is still being made does not count: an answer goes first)
    private var isBriefAudible: Bool { briefPlaying || !briefQueue.isEmpty }

    /// A short notice ("대화를 종료할게요.") is still being said
    var isBriefSpeaking: Bool { isBriefAudible || !briefJobs.isEmpty }

    /// The words are over, only the silence behind them is still running: the next sentence can be handed over
    /// - Parameter rest: how long that silence is
    func briefIsSaid(within rest: TimeInterval) -> Bool {
        guard briefPlaying, briefQueue.isEmpty, briefJobs.isEmpty, let left = briefPlayer.left else { return false }
        return left <= rest
    }

    func stopSpeaking() {
        AudioDataPlayer.shared.stop()
        if appleSynthesizer.isSpeaking { appleSynthesizer.stopSpeaking(at: .immediate) }
        isSpeaking = false
        stopBargeListening()
        bargeRestarts = 0
        unspoken.removeAll()
        forgetSpoken()
        speakToken += 1
        streamOpen = false
        streamQueue.removeAll()
        streamBusy = false
        streamAppleOnly = false
        naturalJob?.cancel()
        naturalJob = nil
        naturalReady.removeAll()
        naturalPlaying = 0
        naturalBefore = nil
        streamRetryScheduled = false
        activeUtterances.removeAll()
    }

    // MARK: Cutting in (the user speaks while the answer is read out)

    /// Words already heard when the user cut in – the command starts with them
    private var commandPrefix = ""
    private var bargeRequest: SFSpeechAudioBufferRecognitionRequest?
    private var bargeTask: SFSpeechRecognitionTask?
    private var bargeSession = 0
    /// Everything being spoken in this answer: the microphone picks it up, and it must not count as the user's words
    private var ownVoice = OwnVoice()
    private var briefVoice = OwnVoice()
    private var spokenLast = ""
    private(set) var lastBrief = ""
    /// The app says a wake word itself ("“민자야”라고 불러 주세요"): then it does not call
    private var saysWakeWord = false
    /// What was said to the end last, and when: its last word may still be in the air when the listening starts
    private var ending: (forms: [String], at: Date)?
    /// The first word of this listening came so soon that it may be the end of the answer
    private var mayHearEnding: Bool?
    /// A yes or no is awaited: a clear yes is passed on at once
    var awaited: FreshQuestion.Awaited?
    /// Commands that are complete as they are; nil: the usual pause
    var quickPause: ((String) -> TimeInterval?)?
    /// Somebody thinks aloud: a longer silence between two sentences is not the end (`ThinkTalk.pause`)
    var patientPause: TimeInterval?
    /// When the last new word of the command came
    private(set) var lastWordAt = Date()

    private func noteSpoken(_ text: String) {
        ownVoice.say(echoes(of: text))
        spokenLast = text
        saysWakeWord = saysWakeWord || WakeWord.match(in: text) != nil
    }

    private func forgetSpoken() {
        ownVoice = OwnVoice()
        spokenLast = ""
        saysWakeWord = false
    }

    private func noteSpokenToTheEnd(_ text: String) {
        guard !text.isEmpty else { return }
        ending = (echoes(of: text), Date())
    }

    /// What the microphone may pick up: the app's own voice says "아이에스오 만 사천일" where "ISO 14001" is written,
    /// and the recognition may write down either
    private func echoes(of text: String) -> [String] {
        speaksNaturally ? [text, KoreanReading.spoken(text)] : [text]
    }

    /// The first words after an answer without the answer's own last ones
    private func withoutEnding(_ heard: String) -> String {
        guard let ending, !heard.isEmpty else { return heard }
        let may = mayHearEnding ?? (Date().timeIntervalSince(ending.at) < OwnVoice.fades)
        mayHearEnding = may
        return may ? OwnVoice.withoutEnding(heard, last: ending.forms) : heard
    }

    /// What a notice said some time ago is no echo any more: the same words are the user's
    private func forgetOldNotice() {
        if !isBriefSpeaking, Date().timeIntervalSince(max(lastBriefAt, lastBriefEnd)) > Self.noticeEchoes { briefVoice = OwnVoice() }
    }
    private static let noticeEchoes: TimeInterval = 10
    private static let bargeRestPause: UInt64 = 500_000_000

    /// Apple ends a recognition after a minute or when nobody speaks: a long answer could not be stopped by voice any more
    private func renewBargeListening() {
        stopBargeListening()
        let session = bargeSession
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.bargeRestPause)
            guard let self, self.isSpeaking, self.bargeRequest == nil, self.bargeSession == session else { return }
            self.startBargeListening()
        }
    }

    private func startBargeListening() {
        forgetOldNotice()
        // Beside a route or video the other app's voice would cut every answer off
        guard bargeInEnabled, !meetingMode, !AudioSessionManager.shared.beside, !AudioSessionManager.shared.quiet, bargeRequest == nil, listenMode == nil else { return }
        guard let recognizer = speechRecognizer, recognizer.isAvailable else { return }
        do { try ensureEngineRunning() } catch { return }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.contextualStrings = WakeWord.contextualStrings + MetaCall.hints
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        bargeRequest = request
        sink.set(request)
        bargeSession += 1
        let session = bargeSession
        bargeTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isOver = error != nil || result?.isFinal == true
            Task { @MainActor [weak self] in
                guard let self, self.bargeSession == session, self.isSpeaking else { return }
                if let text { self.handleBargeTranscript(text) }
                guard isOver, self.bargeSession == session, self.isSpeaking else { return }
                self.renewBargeListening()
            }
        }
    }

    /// Switched off in Settings while an answer is being spoken
    func stopCuttingIn() { stopBargeListening() }

    private func stopBargeListening() {
        guard bargeRequest != nil else { return }
        bargeSession += 1
        sink.set(nil)
        bargeRequest?.endAudio()
        bargeRequest = nil
        bargeTask?.cancel()
        bargeTask = nil
    }

    /// Decide whether what the microphone hears is the user – and not the app's own voice or a stray noise
    private func handleBargeTranscript(_ text: String) {
        if MetaCall.isHeard(in: text), !MetaCall.hints.contains(where: { ownVoice.says($0) || briefVoice.says($0) }) {
            giveWayToMeta()
            return
        }
        // The wake word always works
        if !saysWakeWord, let command = WakeWord.command(in: text) {
            cutIn(heard: command)
            return
        }
        // Out of the iPhone's loudspeaker (or a car's) the microphone hears the whole answer, partly misheard
        let outLoud = !AudioSessionManager.shared.soundIsOnEars
        // "네" before the question is over: on the glasses the question itself is hardly heard
        if !outLoud, let yes = awaited?.yesInside(text) {
            cutIn(heard: yes)
            return
        }
        // Both the answer and a short notice before it may be heard
        guard briefVoice.verdict(on: text, outLoud: outLoud) != .ignore else { return }
        switch ownVoice.verdict(on: text, outLoud: outLoud) {
        case .ignore: return
        case .stop: cutIn(heard: "")
        case .command(let words): cutIn(heard: words)
        }
    }

    /// What was left of the answer when the user cut in
    private(set) var cutOffText = ""

    private func cutIn(heard: String) {
        cutOffText = unspokenText
        stopSpeaking()
        Chime.shared.play()
        onBargeIn?(heard)
    }

    // MARK: Streaming speech (the answer is spoken sentence by sentence while it is still arriving)

    /// More sentences may still come – the speech only counts as finished after `endStream()`
    private var streamOpen = false
    private var streamQueue: [String] = []
    /// ElevenLabs: one sentence is being fetched or played
    private var streamBusy = false
    /// ElevenLabs failed once → the rest of this answer uses the iPhone voice (no two voices at once)
    private var streamAppleOnly = false
    private var streamRetryScheduled = false
    /// Utterances of the iPhone voice that are queued or playing
    private var activeUtterances = Set<ObjectIdentifier>()
    /// Changes with every stop – late callbacks of an old answer are ignored
    private var speakToken = 0
    private let streamRetryDelay: UInt64 = 150_000_000

    /// Nothing queued and nothing playing right now
    var isStreamQuiet: Bool {
        streamQueue.isEmpty && !streamBusy && activeUtterances.isEmpty && naturalJob == nil && naturalReady.isEmpty
    }

    /// Start a spoken answer whose sentences arrive one after the other
    func beginStream() {
        stopSpeaking()
        isSpeaking = true
        streamOpen = true
        if speaksNaturally { naturalVoice.prepare() }
        startBargeListening()
    }

    func streamSay(_ sentence: String) {
        guard isSpeaking, streamOpen else { return }
        let text = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        noteSpoken(text)
        let pieces = speaksNaturally ? KoreanReading.pieces(text) : []
        unspoken += pieces.isEmpty ? [text] : pieces
        streamQueue += pieces.isEmpty ? [text] : pieces
        pumpStream()
    }

    /// No more sentences will come – when the queue is spoken, the usual "finished" callback fires
    func endStream() {
        guard streamOpen else { return }
        streamOpen = false
        pumpStream()
    }

    private func pumpStream() {
        guard isSpeaking else { return }
        // "Working on it." (other synthesizer) is still being said → wait instead of talking over it
        if isBriefAudible {
            guard !streamRetryScheduled else { return }
            streamRetryScheduled = true
            let token = speakToken
            let delay = streamRetryDelay
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: delay)
                guard let self, self.speakToken == token else { return }
                self.streamRetryScheduled = false
                self.pumpStream()
            }
            return
        }
        if let client = elevenLabsClient, !streamAppleOnly {
            guard !streamBusy else { return }
            guard !streamQueue.isEmpty else { finishStreamIfDone(); return }
            let text = streamQueue.removeFirst()
            streamBusy = true
            let token = speakToken
            let voiceId = elevenLabsVoiceId
            Task { [weak self] in
                do {
                    let audio = try await client.synthesize(text: text, voiceId: voiceId)
                    guard let self, self.speakToken == token, self.isSpeaking else { return }
                    AudioDataPlayer.shared.play(data: audio) { [weak self] in
                        guard let self, self.speakToken == token else { return }
                        self.streamBusy = false
                        self.sentenceSpoken()
                        self.pumpStream()
                    }
                } catch {
                    guard let self, self.speakToken == token, self.isSpeaking else { return }
                    self.streamBusy = false
                    self.streamAppleOnly = true
                    self.speakWithApple(text)
                    self.pumpStream()
                }
            }
        } else if speaksNaturally, !streamAppleOnly {
            pumpNaturalVoice()
        } else {
            // The app's own voice gave up in the middle: what it has made comes first
            guard !streamBusy, naturalJob == nil else { return }
            guard naturalReady.isEmpty else { playNaturalVoice(); return }
            while !streamQueue.isEmpty { speakWithApple(streamQueue.removeFirst()) }
            finishStreamIfDone()
        }
    }

    // MARK: Answers with the app's own voice

    /// The sentence that is being made
    private var naturalJob: NaturalVoice.Job?
    /// One or more pieces of the answer, made in one go
    private struct MadeSound {
        let wave: Data
        let pieces: [String]
        var letters: Int { pieces.reduce(0) { $0 + $1.count } }
    }
    /// Made and not played yet
    private var naturalReady: [MadeSound] = []
    /// Letters of what is playing
    private var naturalPlaying = 0
    /// The last piece of this answer that was given to the voice
    private var naturalBefore: String?
    private static let naturalAhead = 2
    private static let naturalStep: TimeInterval = 0.25

    /// One sentence plays while the next ones are being made
    private func pumpNaturalVoice() {
        if naturalJob == nil, naturalReady.count < Self.naturalAhead, !streamQueue.isEmpty {
            let ahead = naturalReady.reduce(naturalPlaying) { $0 + $1.letters }
            let pieces = Array(streamQueue.prefix(KoreanReading.joinable(streamQueue, ahead: ahead)))
            streamQueue.removeFirst(pieces.count)
            // In front of a sentence, not after it: the last one is over at once
            let pause = naturalBefore.map { KoreanReading.goesOn($0) ? 0 : NaturalVoiceEngine.betweenSentences } ?? 0
            naturalBefore = pieces.last
            let token = speakToken
            let job = naturalVoice.make(pieces.joined(separator: " "), speed: readsBook ? bookAnswerPace?.rate ?? 1 : 1, pause: pause, voice: answerVoice.rawValue) { [weak self] wave in
                MainActor.assumeIsolated {
                    guard let self, self.speakToken == token, self.isSpeaking else { return }
                    self.naturalJob = nil
                    if let wave { self.naturalReady.append(MadeSound(wave: wave, pieces: pieces)) } else { self.leaveNaturalVoice(at: pieces) }
                    self.pumpStream()
                }
            }
            naturalJob = job
            watchNaturalVoice(job, pieces: pieces, token: token)
        }
        playNaturalVoice()
        finishStreamIfDone()
    }

    private func playNaturalVoice() {
        guard !streamBusy, !naturalReady.isEmpty else { return }
        streamBusy = true
        let token = speakToken
        let sound = naturalReady.removeFirst()
        naturalPlaying = sound.letters
        AudioDataPlayer.shared.play(data: sound.wave) { [weak self] in
            guard let self, self.speakToken == token else { return }
            self.streamBusy = false
            self.naturalPlaying = 0
            sound.pieces.forEach { _ in self.sentenceSpoken() }
            self.pumpStream()
        }
    }

    /// Silence is worse than another voice: nothing to hear for some seconds → the iPhone's voice says the rest
    private func watchNaturalVoice(_ job: NaturalVoice.Job, pieces: [String], token: Int) {
        Task { [weak self] in
            var silent: TimeInterval = 0
            // An answer in the middle of a book: the next sentence of the book may just be in the making
            while silent < (self?.readsBook == true ? Self.readingPatience / 2 : Self.naturalVoicePatience) {
                try? await Task.sleep(nanoseconds: UInt64(Self.naturalStep * 1_000_000_000))
                guard let self, self.speakToken == token, self.naturalJob === job else { return }
                silent = self.streamBusy || !self.naturalReady.isEmpty ? 0 : silent + Self.naturalStep
            }
            guard let self else { return }
            job.cancel()
            self.naturalJob = nil
            self.leaveNaturalVoice(at: pieces)
            self.pumpStream()
        }
    }

    private func leaveNaturalVoice(at pieces: [String]) {
        streamQueue.insert(contentsOf: pieces, at: 0)
        streamAppleOnly = true
        noteNaturalVoiceFailed()
    }

    private func finishStreamIfDone() {
        if !streamOpen, isStreamQuiet { finishSpeaking() }
    }

    /// One utterance of the iPhone voice ended (stale ones from a stopped answer are not in the set)
    fileprivate func utteranceFinished(_ id: ObjectIdentifier) {
        guard activeUtterances.remove(id) != nil else { return }
        sentenceSpoken()
        guard activeUtterances.isEmpty else { return }
        if streamOpen || !streamQueue.isEmpty || streamBusy {
            pumpStream()
        } else {
            finishSpeaking()
        }
    }

    /// Sentences of the current answer that have not been spoken to the end, in order
    private var unspoken: [String] = []

    private func sentenceSpoken() {
        if !unspoken.isEmpty { unspoken.removeFirst() }
    }

    /// What is left of the answer (a phone call cuts it off) – ask before `stopSpeaking()`
    var unspokenText: String { isSpeaking ? unspoken.joined(separator: " ") : "" }

    private func finishSpeaking() {
        guard isSpeaking else { return }
        isSpeaking = false
        stopBargeListening()
        noteSpokenToTheEnd(spokenLast)
        forgetSpoken()
        onSpeechFinished?()
    }

    private func speakWithApple(_ text: String) {
        try? AudioSessionManager.shared.configureForVoiceChat()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.chosenVoice(id: appleVoiceId, code: languageCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        activeUtterances.insert(ObjectIdentifier(utterance))
        appleSynthesizer.speak(utterance)
    }

    /// The chosen voice if set and it matches the language; otherwise the best installed voice
    /// (Premium > Enhanced > Standard). Falls back across region variants (e.g. any ko-… voice).
    private static func chosenVoice(id: String, code: String) -> AVSpeechSynthesisVoice? {
        let prefix = String(code.prefix(2))
        if !id.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: id), voice.language.hasPrefix(prefix) {
            return voice
        }
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(prefix) }
        return voices.first { $0.quality == .premium }
            ?? voices.first { $0.quality == .enhanced }
            ?? voices.first
            ?? AVSpeechSynthesisVoice(language: code)
    }
}

extension SpeechManager: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            if self.briefUtteranceId == id { self.briefEnded(self.briefToken) } else { self.utteranceFinished(id) }
        }
    }

    /// Ended by iOS (this app forgets the sentence before it stops one): without it the app would "speak" for ever
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speechSynthesizer(synthesizer, didFinish: utterance)
    }
}

enum SpeechError: LocalizedError {
    case recognizerUnavailable(String)
    case inputNotReady

    var errorDescription: String? {
        switch self {
        case .recognizerUnavailable(let code):
            return tr("Speech recognition for \(code) is not available – check the language in Settings", "\(code) 음성 인식을 쓸 수 없어요 – 설정에서 언어를 확인하세요")
        case .inputNotReady:
            return tr("Microphone not ready yet – please tap again", "마이크가 아직 준비되지 않았어요 – 다시 눌러 주세요")
        }
    }
}

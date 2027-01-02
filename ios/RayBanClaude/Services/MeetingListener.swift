import AVFoundation

/// Hears a meeting with the app's own recognition (`MeetingTranscriber`): takes the microphone's sound as it comes,
/// brings it to 16 kHz, cuts it into pieces (`MeetingChunker`) and writes them down one after the other, off the
/// audio thread and off the main thread. `append` is called from the audio thread – hence the lock.
final class MeetingListener: @unchecked Sendable {
    /// So many pieces may wait to be written down; more than that means the iPhone cannot keep up, and the oldest
    /// talk would arrive minutes late – then a piece is left out and counted
    static let maxWaiting = 4
    static let threads: Int32 = 2

    private let lock = NSLock()
    private let work = DispatchQueue(label: "com.raybanclaude.meeting-transcriber", qos: .userInitiated)
    private var active = false
    private var shaper = SoundShaper(.voice)
    private var chunker = MeetingChunker()
    private var onset = VoiceOnset()

    /// Shorter pieces while another language is being interpreted (the piece that is growing simply ends sooner)
    func setQuick(_ quick: Bool) {
        lock.lock()
        chunker.quick = quick
        lock.unlock()
    }
    private var tally = MeetingEngineCounts()
    private var waiting = 0
    private var wrongFormat = 0
    /// Every meeting gets a number: what a finished meeting still has in the works is not handed to the next one
    private var meeting = 0
    /// Only touched on `work`
    private var transcriber: MeetingTranscriber?
    private var loadFailed = false

    /// A piece of talk, written down. Called on the main thread.
    var onText: ((String) -> Void)?
    /// Somebody begins or stops speaking into a reading, before there are words. Called on the main thread.
    var onVoice: ((VoiceOnset.Event) -> Void)?

    /// Whether the last voice was meant for the app
    func judgeVoice(meant: Bool) {
        lock.lock()
        if meant { onset.wasRight() } else { onset.wasMistaken() }
        lock.unlock()
    }
    /// The model could not be opened. Called on the main thread, once.
    var onFailure: (() -> Void)?
    /// For checks: makes the recognizer (the app takes the one it has fetched)
    var makeTranscriber: () -> MeetingTranscriber? = { MeetingTranscriber.fetched(threads: MeetingListener.threads) }

    var counts: MeetingEngineCounts {
        lock.lock()
        defer { lock.unlock() }
        return tally
    }

    /// Pieces that arrived in a form other than 16 kHz (the conversion failed) and were left out
    var unusablePieces: Int {
        lock.lock()
        defer { lock.unlock() }
        return wrongFormat
    }

    /// A meeting begins: fresh numbers, and the model is opened ahead of the first piece
    func begin() {
        lock.lock()
        meeting += 1
        tally = MeetingEngineCounts()
        wrongFormat = 0
        waiting = 0
        chunker.reset()
        chunker.quick = false
        chunker.answers = false
        chunker.talk = false
        lock.unlock()
        work.async { [weak self] in self?.load() }
    }

    /// Listening runs (again)
    func start() {
        lock.lock()
        active = true
        lock.unlock()
    }

    /// Waits for a short answer; `begin` has opened the model before
    /// - Parameter talk: not only a word, but anything said into the reading
    func startForAnswer(talk: Bool = false) {
        lock.lock()
        chunker.reset()
        chunker.talk = talk
        chunker.answers = true
        onset.reset()
        active = true
        lock.unlock()
    }

    /// Listening stops for a moment (a command, an answer out loud) or for good: what was heard so far is written down
    func pause() {
        lock.lock()
        guard active else { return lock.unlock() }
        active = false
        if chunker.answers {
            // Whatever comes now is no answer any more
            chunker.reset()
            shaper = SoundShaper(.voice)
            meeting += 1
            waiting = 0
            return lock.unlock()
        }
        let rest = chunker.flush()
        shaper = SoundShaper(.voice)
        lock.unlock()
        if let rest { enqueue(rest) }
    }

    /// The meeting is over: the model leaves the memory once the last piece is written down
    /// - Parameter done: called on the main thread behind the last `onText`
    func end(done: (() -> Void)? = nil) {
        pause()
        work.async { [weak self] in
            self?.transcriber = nil
            if let done { DispatchQueue.main.async(execute: done) }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        guard active else { return lock.unlock() }
        let voice = shaper.shape(buffer)
        guard voice.format.sampleRate == SoundShaper.voiceRate, let data = voice.floatChannelData, voice.frameLength > 0 else {
            wrongFormat += 1
            return lock.unlock()
        }
        let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(voice.frameLength)))
        let pieces = chunker.add(samples)
        let voices = chunker.talk ? onset.add(samples) : []
        lock.unlock()
        voices.forEach { voice in DispatchQueue.main.async { [weak self] in self?.onVoice?(voice) } }
        pieces.forEach(enqueue)
    }

    private func enqueue(_ piece: [Float]) {
        lock.lock()
        if MeetingChunker.isSilence(piece) {
            tally.silent += 1
            return lock.unlock()
        }
        guard waiting < Self.maxWaiting else {
            tally.skipped += 1
            return lock.unlock()
        }
        waiting += 1
        let number = meeting
        lock.unlock()
        work.async { [weak self] in self?.write(piece, of: number) }
    }

    /// The model was fetched (again)
    func tryAgain() {
        work.async { [weak self] in self?.loadFailed = false }
    }

    private func load() {
        guard transcriber == nil, !loadFailed else { return }
        transcriber = makeTranscriber()
        guard transcriber == nil else { return }
        loadFailed = true
        DispatchQueue.main.async { [weak self] in self?.onFailure?() }
    }

    private func write(_ piece: [Float], of number: Int) {
        load()
        let started = Date()
        let text = transcriber?.transcribe(piece) ?? ""
        let seconds = Double(piece.count) / Double(MeetingChunker.rate)
        lock.lock()
        let current = number == meeting
        if current {
            waiting = max(0, waiting - 1)
            tally.note(seconds: seconds, loudness: MeetingChunker.loudness(piece), work: Date().timeIntervalSince(started), text: text)
        }
        lock.unlock()
        guard current, MeetingChunker.isTalk(text) else { return }
        DispatchQueue.main.async { [weak self] in self?.onText?(text) }
    }
}

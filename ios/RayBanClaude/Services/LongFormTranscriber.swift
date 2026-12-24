import AVFoundation
import Speech

/// Something that turns the meeting's sound into text besides the classic recognition
protocol MeetingEngine: AnyObject {
    /// Called from the audio thread with what the microphone delivers
    func feed(_ buffer: AVAudioPCMBuffer)
    func stop()
}

enum LongFormUnavailable: Error {
    case device
    case language
    case format
}

/// The meeting is transcribed with Apple's transcriber for long speech (iOS 26). The classic recognition is made
/// for short commands spoken close to the microphone: on the device it returned next to nothing for a lecture
/// played in the room. This one is made for lectures, meetings and speakers who are not close to the microphone.
/// Everything stays on the iPhone.
@available(iOS 26.0, *)
final class LongFormTranscriber: MeetingEngine, @unchecked Sendable {
    private let lock = NSLock()
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let input: AsyncStream<AnalyzerInput>.Continuation
    private var converter: AVAudioConverter?
    private var converterSource: AVAudioFormat?
    private var results: Task<Void, Never>?
    private var stopped = false
    /// Room for the frames a sample rate conversion may add at the edges
    private static let extraFrames: AVAudioFrameCount = 64

    private init(analyzer: SpeechAnalyzer, format: AVAudioFormat, input: AsyncStream<AnalyzerInput>.Continuation) {
        self.analyzer = analyzer
        self.format = format
        self.input = input
    }

    /// - Parameter onDownload: The language model is not on the iPhone yet and is being fetched (once)
    /// - Parameter onResult: Text of the phrase being spoken; `true` when the phrase is complete
    /// - Parameter onEnd: The transcriber stopped by itself (with the reason, if it failed)
    static func make(languageCode: String,
                     onDownload: @escaping @Sendable () -> Void,
                     onResult: @escaping @Sendable (String, Bool) -> Void,
                     onEnd: @escaping @Sendable (String?) -> Void) async throws -> LongFormTranscriber {
        let available = await SpeechTranscriber.isAvailable
        guard available else { throw LongFormUnavailable.device }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: languageCode)) else {
            throw LongFormUnavailable.language
        }
        let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            onDownload()
            try await request.downloadAndInstall()
        }
        // Whatever the microphone delivers is converted to this – another format gives no text and no error
        let best: AVAudioFormat? = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        guard let best else { throw LongFormUnavailable.format }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let engine = LongFormTranscriber(analyzer: analyzer, format: best, input: continuation)
        engine.results = Task {
            do {
                for try await result in transcriber.results {
                    onResult(String(result.text.characters), result.isFinal)
                }
                onEnd(nil)
            } catch {
                onEnd(error.localizedDescription)
            }
        }
        try await analyzer.start(inputSequence: stream)
        return engine
    }

    func feed(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard !stopped, buffer.frameLength > 0 else { return }
        if converterSource != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converterSource = buffer.format
        }
        guard let converter, buffer.format.sampleRate > 0 else { return }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + Self.extraFrames
        guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
        var given = false
        var failure: NSError?
        let status = converter.convert(to: converted, error: &failure) { _, inputStatus in
            if given {
                inputStatus.pointee = .noDataNow
                return nil
            }
            given = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, converted.frameLength > 0 else { return }
        input.yield(AnalyzerInput(buffer: converted))
    }

    func stop() {
        lock.lock()
        let wasStopped = stopped
        stopped = true
        lock.unlock()
        guard !wasStopped else { return }
        input.finish()
        results?.cancel()
        let analyzer = analyzer
        Task { await analyzer.cancelAndFinishNow() }
    }
}

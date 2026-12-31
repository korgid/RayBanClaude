import Foundation

/// The meeting's own recognition: the SenseVoice model, run on the iPhone by sherpa-onnx (Apache 2.0). Apple's
/// on-device recognition wrote down nothing from the room on the user's iPhone SE 3 with iOS 18 ("No speech detected");
/// this model wrote down the same room's recording almost word for word (2026-12-25). Nothing leaves the iPhone.
/// One piece at a time, from one thread at a time.
final class MeetingTranscriber {
    static let modelName = "sensevoice.int8"
    static let modelType = "onnx"
    static let tokensName = "sensevoice-tokens"
    static let tokensType = "txt"
    private static let rate: Int32 = 16_000
    private static let features: Int32 = 80

    private let recognizer: OpaquePointer

    /// The language the next recognizer is opened for: "ko" for a meeting, and for the live translation the
    /// language the user named ("en", "ja", "zh", "yue"). Set for Korean, the engine writes Japanese from a room
    /// down as Korean syllables without meaning (the user's iPhone, 2026-12-26); set for Japanese, Korean still
    /// comes out as Korean (measured). Set before the meeting begins.
    static var language = "ko"

    /// Where the model lies on the iPhone (`EngineStore`); nil until it has been fetched. Set while no meeting is running
    static var folder: String?

    /// Set while the model is being opened. Still set at the next start: the app ended there, so the files are looked at first
    private static let openingKey = "RayBanClaudeMeetingModelOpening"
    static var endedWhileOpening: Bool { UserDefaults.standard.bool(forKey: openingKey) }
    static func forgetOpening() { UserDefaults.standard.removeObject(forKey: openingKey) }

    /// The model the iPhone has fetched, nil when it is not there
    static func fetched(threads: Int32) -> MeetingTranscriber? {
        guard let folder else { return nil }
        UserDefaults.standard.set(true, forKey: openingKey)
        defer { forgetOpening() }
        return MeetingTranscriber(model: "\(folder)/\(modelName).\(modelType)", tokens: "\(folder)/\(tokensName).\(tokensType)", language: language, threads: threads)
    }

    init?(model: String, tokens: String, language: String, threads: Int32) {
        guard FileManager.default.fileExists(atPath: model), FileManager.default.fileExists(atPath: tokens) else { return nil }
        // The C strings must live until the recognizer is made
        let texts: [String] = [model, tokens, language, "cpu", "greedy_search"]
        let strings: [UnsafeMutablePointer<CChar>?] = texts.map { text in strdup(text) }
        defer { strings.forEach { free($0) } }
        var config = SherpaOnnxOfflineRecognizerConfig()
        config.feat_config.sample_rate = Self.rate
        config.feat_config.feature_dim = Self.features
        config.model_config.sense_voice.model = UnsafePointer(strings[0])
        config.model_config.tokens = UnsafePointer(strings[1])
        config.model_config.sense_voice.language = UnsafePointer(strings[2])
        config.model_config.sense_voice.use_itn = 1
        config.model_config.num_threads = threads
        config.model_config.debug = 0
        config.model_config.provider = UnsafePointer(strings[3])
        config.decoding_method = UnsafePointer(strings[4])
        guard let made = SherpaOnnxCreateOfflineRecognizer(&config) else { return nil }
        recognizer = made
    }

    deinit {
        SherpaOnnxDestroyOfflineRecognizer(recognizer)
    }

    /// - Parameter samples: 16 kHz, one channel, -1…1
    func transcribe(_ samples: [Float]) -> String {
        guard !samples.isEmpty, let stream = SherpaOnnxCreateOfflineStream(recognizer) else { return "" }
        defer { SherpaOnnxDestroyOfflineStream(stream) }
        samples.withUnsafeBufferPointer { SherpaOnnxAcceptWaveformOffline(stream, Self.rate, $0.baseAddress, Int32($0.count)) }
        SherpaOnnxDecodeOfflineStream(recognizer, stream)
        guard let result = SherpaOnnxGetOfflineStreamResult(stream) else { return "" }
        defer { SherpaOnnxDestroyOfflineRecognizerResult(result) }
        guard let text = result.pointee.text else { return "" }
        return MeetingChunker.clean(String(cString: text))
    }
}

import Foundation
#if os(iOS)
import os
#endif

/// A sentence as sound, one channel, -1…1
struct SpokenSound {
    var samples: [Float]
    var rate: Int
}

/// The app's own voice: Supertonic 3 (voice 1, chosen by the user from ten samples on 2026-12-25), run by the same
/// sherpa-onnx that writes the meetings down. Nothing leaves the iPhone. One sentence at a time, from one thread at a time.
final class NaturalVoiceEngine {
    /// Names on the iPhone (`EnginePack`); `Engine/voice.sh` gives the files for the checks the same ones
    static let files = ["supertonic-duration.onnx", "supertonic-text.onnx", "supertonic-estimator.onnx", "supertonic-vocoder.onnx",
                        "supertonic-tts.json", "supertonic-indexer.bin", "supertonic-voices.bin"]
    /// Voice 1. The file holds all ten, so another one needs no download and no more memory
    static let voice: Int32 = 0
    /// As in the samples the user listened to
    private static let steps: Int32 = 8
    /// The same sentence sounds the same every time
    private static let korean = #"{"lang":"ko","seed":7}"#
    private static let english = #"{"lang":"en","seed":7}"#

    private let engine: OpaquePointer

    init?(folder: String, threads: Int32) {
        let paths = Self.files.map { folder + "/" + $0 }
        // The engine ends the whole app when a file is missing: look first
        guard Self.isComplete(folder) else { return nil }
        // The C strings must live until the voice is made
        let strings: [UnsafeMutablePointer<CChar>?] = (paths + ["cpu"]).map { strdup($0) }
        defer { strings.forEach { free($0) } }
        var config = SherpaOnnxOfflineTtsConfig()
        config.model.supertonic.duration_predictor = UnsafePointer(strings[0])
        config.model.supertonic.text_encoder = UnsafePointer(strings[1])
        config.model.supertonic.vector_estimator = UnsafePointer(strings[2])
        config.model.supertonic.vocoder = UnsafePointer(strings[3])
        config.model.supertonic.tts_json = UnsafePointer(strings[4])
        config.model.supertonic.unicode_indexer = UnsafePointer(strings[5])
        config.model.supertonic.voice_style = UnsafePointer(strings[6])
        config.model.provider = UnsafePointer(strings[7])
        config.model.num_threads = threads
        config.max_num_sentences = 1
        guard let made = SherpaOnnxCreateOfflineTts(&config) else { return nil }
        engine = made
    }

    deinit { SherpaOnnxDestroyOfflineTts(engine) }

    static func isComplete(_ folder: String) -> Bool {
        files.allSatisfy { name in
            let size = (try? FileManager.default.attributesOfItem(atPath: folder + "/" + name)[.size] as? NSNumber)?.intValue ?? 0
            return size > 1_000
        }
    }

    /// nil: there is nothing to say in it, or the voice gave no sound
    /// - Parameter rest: the longest silence within it and the one behind it; nil = as the voice makes them
    func speak(_ text: String, speed: Float, rest: TimeInterval? = nil, voice: Int32 = NaturalVoiceEngine.voice) -> SpokenSound? {
        // An English sentence in between is said in English by the same voice; other languages are not
        guard let (reading, isKorean) = KoreanReading.sayable(text) else { return nil }
        // Cut at a comma: with the comma the voice stays up, without it the model ends the sentence there
        let spoken = isKorean ? reading + (KoreanReading.goesOn(text) ? "," : "") : reading
        // Every sentence at the same tempo, whoever says it and wherever: notices and answers used to be left as the voice made them,
        // and "독서를 마칠게요" came a quarter faster than the book (user, 2027-01-02). By stretching, see `evened`
        guard let first = sound(spoken, isKorean: isKorean, speed: 1, voice: voice) else { return nil }
        let even = isKorean ? Self.evened(speed, syllables: reading, in: first) : Self.atRate(speed, first)
        // Loudness first: what counts as silence depends on it. The faint end of a word passed for silence before and was heard afterwards
        let level = Self.levelled(even)
        return rest.map { Self.paced(level, rest: $0, stops: Self.stops(in: spoken)) } ?? level
    }

    /// Suddenly faster (user, 2027-01-01). Measured with this voice, in syllables a second: at normal speed long sentences 6.2 to 6.8,
    /// "그는 왔다." 8.3. Asked to speak slowly it mostly makes longer pauses: at 70 % 5.8 to 7.9 instead of 4.6. So the voice
    /// always speaks at normal speed, and the sound is stretched or shortened at the same pitch. Fast, too: asked for 1.5 the voice itself
    /// swallows syllables (36 of 153 letters not recognized), shortened 0 at 1.5, 0 at 1.8 and 4 at 2.0 (cloud, 2027-01-01)
    static func evened(_ speed: Float, syllables text: String, in sound: SpokenSound) -> SpokenSound {
        let count = syllables(in: text)
        let step = sound.rate / 50
        guard count >= fewestSyllables, step > 0, sound.samples.count > step else { return atRate(speed, sound) }
        let voiced = stride(from: 0, to: sound.samples.count - step, by: step).filter { loudness(Array(sound.samples[$0..<($0 + step)])) > quiet }.count
        guard voiced > 0 else { return atRate(speed, sound) }
        let longer = Float(count) * 50 / Float(voiced) / (tempo * speed)
        guard abs(longer - 1) > evenEnough else { return sound }
        return SpokenSound(samples: stretched(sound.samples, rate: sound.rate, by: min(max(longer, 1 / mostChange), mostChange)), rate: sound.rate)
    }
    /// A foreign word in between ("Claude") has about as many as it has groups of vowels; left out, the sentence would be taken for
    /// a slow one and made faster
    static func syllables(in text: String) -> Int {
        var (count, inVowel) = (0, false)
        for scalar in text.lowercased().unicodeScalars {
            let isVowel = "aeiouy".unicodeScalars.contains(scalar)
            if (0xAC00...0xD7A3).contains(scalar.value) || isVowel && !inVowel { count += 1 }
            inVowel = isVowel
        }
        return count
    }
    /// English, or too short for counting
    private static func atRate(_ speed: Float, _ sound: SpokenSound) -> SpokenSound {
        speed == 1 || speed <= 0 ? sound : SpokenSound(samples: stretched(sound.samples, rate: sound.rate, by: 1 / speed), rate: sound.rate)
    }
    private static let fewestSyllables = 3
    private static let tempo: Float = 6.5
    private static let evenEnough: Float = 0.07
    private static let mostChange: Float = 2.2

    /// Longer or shorter at the same pitch: short pieces are laid over each other where their waves fit best (WSOLA)
    static func stretched(_ samples: [Float], rate: Int, by factor: Float) -> [Float] {
        let half = rate * 15 / 1000, reach = rate * 8 / 1000, coarse = max(rate / 11_000, 1)
        guard half > 0, samples.count > 4 * half + 2 * reach else { return samples }
        let fade = (0..<half).map { 0.5 - 0.5 * cos(Float.pi * Float($0) / Float(half)) }
        var result = Array(samples[..<half])
        result.reserveCapacity(Int(Float(samples.count) * factor) + 2 * half)
        // What would follow by itself on the piece laid down last
        var next = half
        samples.withUnsafeBufferPointer { wave in
            while next + half <= wave.count {
                let ideal = Int(Float(result.count) / factor)
                guard ideal + half <= wave.count else { break }
                var (best, score) = (min(max(ideal, 0), wave.count - half), -Float.infinity)
                for start in stride(from: max(ideal - reach, 0), through: min(ideal + reach, wave.count - half), by: coarse) {
                    var (product, energy) = (Float(0), Float(1e-6))
                    for index in stride(from: 0, to: half, by: coarse) {
                        product += wave[start + index] * wave[next + index]
                        energy += wave[start + index] * wave[start + index]
                    }
                    let fit = product / energy.squareRoot()
                    if fit > score { (best, score) = (start, fit) }
                }
                for index in 0..<half { result.append(wave[next + index] * (1 - fade[index]) + wave[best + index] * fade[index]) }
                next = best + half
            }
        }
        return result
    }

    private func sound(_ spoken: String, isKorean: Bool, speed: Float, voice: Int32) -> SpokenSound? {
        var config = SherpaOnnxGenerationConfig()
        config.sid = voice
        config.num_steps = Self.steps
        config.speed = speed
        let made = (isKorean ? Self.korean : Self.english).withCString { options -> UnsafePointer<SherpaOnnxGeneratedAudio>? in
            config.extra = options
            return SherpaOnnxOfflineTtsGenerateWithConfig(engine, spoken, &config, nil, nil)
        }
        guard let audio = made else { return nil }
        defer { SherpaOnnxDestroyOfflineTtsGeneratedAudio(audio) }
        guard let samples = audio.pointee.samples, audio.pointee.n > 0, audio.pointee.sample_rate > 0 else { return nil }
        let sound = SpokenSound(samples: Array(UnsafeBufferPointer(start: samples, count: Int(audio.pointee.n))), rate: Int(audio.pointee.sample_rate))
        return Self.trimmed(sound)
    }

    // MARK: Sound

    private static let quiet: Float = 0.01
    /// The same in a sentence that has its loudness already
    private static let faint: Float = 0.015
    private static let crackle = 0.005
    private static let leadIn = 0.03
    /// The pause after every piece
    private static let tail = 0.22
    /// What is added to it between two sentences. The model itself pauses 0.40 to 0.46 s there
    static let betweenSentences: TimeInterval = 0.2

    /// Silence in front
    static func delayed(_ sound: SpokenSound, by pause: TimeInterval) -> SpokenSound {
        SpokenSound(samples: [Float](repeating: 0, count: Int(max(0, pause) * Double(sound.rate))) + sound.samples, rate: sound.rate)
    }

    /// The model puts more than half a second of silence before and after every sentence: the wait would be longer for nothing
    static func trimmed(_ sound: SpokenSound) -> SpokenSound? {
        guard let first = sound.samples.firstIndex(where: { abs($0) > quiet }),
              let last = sound.samples.lastIndex(where: { abs($0) > quiet }) else { return nil }
        let start = max(0, first - Int(leadIn * Double(sound.rate)))
        let pause = Int(tail * Double(sound.rate))
        var samples = Array(sound.samples[start..<min(sound.samples.count, last + pause)])
        // No click where the cut is
        let fade = min(samples.count, sound.rate / 200)
        (0..<fade).forEach { step in
            let share = Float(step) / Float(fade)
            samples[step] *= share
            samples[samples.count - 1 - step] *= share
        }
        return SpokenSound(samples: samples, rate: sound.rate)
    }

    /// Silence up to this long belongs to a word ("입구"), and the one of a full stop or a comma is at least so long (measured with both voices)
    private static let inWord = 0.1
    private static let fullStop = 0.4
    /// Shorter than this it is no stop but a consonant
    private static let shortestStop = 0.06

    /// How long a silence of the voice may last. Every one used to be cut to the same length: with "아주 짧게" (0.08 s then) two
    /// sentences ran into each other like two syllables, beside 0.9 s in front of an explanation (measured in a record of the user,
    /// 2027-01-02: "띄어 읽기의 공백의 차이"). Now a breath stays shorter than a full stop, and a full stop longer than the gap in a word
    static func kept(_ silence: TimeInterval, rest: TimeInterval) -> TimeInterval {
        guard silence > inWord, rest > inWord else { return min(silence, rest) }
        return min(silence, inWord + (rest - inWord) * min(1, (silence - inWord) / (fullStop - inWord)))
    }

    /// Sentences that end within the text (example: "왔다. 갔다." = 1, https://regex101.com)
    static func stops(in text: String) -> Int {
        guard let sentenceEnd = try? NSRegularExpression(pattern: "[.!?…][\"'”’)」』]*\\s+(?=\\S)") else { return 0 }
        return sentenceEnd.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// No silence longer than `rest`, and just as much between this piece and the next one
    /// - Parameter stops: so many full stops are in it. The voice does not always rest longer there than at a breath (the build's Mac,
    ///   2027-01-02: 0.1 to 0.25 s, where the same sentence had 0.46 s elsewhere), so the longest silences get exactly `rest`, shorter ones, too
    static func paced(_ sound: SpokenSound, rest: TimeInterval, stops: Int = 0) -> SpokenSound {
        guard let last = sound.samples.lastIndex(where: { abs($0) > faint }) else { return sound }
        let rate = Double(sound.rate), longest = max(1, Int(rest * rate))
        var silences: [Range<Int>] = []
        var begin: Int?
        for (index, sample) in sound.samples[...last].enumerated() {
            if abs(sample) <= faint { begin = begin ?? index } else if let start = begin {
                // A crackle of a few thousandths of a second does not end a silence
                if let before = silences.last, Double(start - before.upperBound) / rate < crackle, index - start > start - before.upperBound {
                    silences[silences.count - 1] = before.lowerBound..<index
                } else {
                    silences.append(start..<index)
                }
                begin = nil
            }
        }
        let atStops = Set(silences.filter { $0.lowerBound > 0 && Double($0.count) / rate >= shortestStop }.sorted { $0.count > $1.count }.prefix(stops).map(\.lowerBound))
        var samples: [Float] = []
        samples.reserveCapacity(sound.samples.count)
        var at = 0
        for silence in silences {
            samples += sound.samples[at..<silence.lowerBound]
            at = silence.upperBound
            let wanted = atStops.contains(silence.lowerBound) ? longest : max(1, Int((kept(Double(silence.count) / rate, rest: rest) * rate).rounded()))
            // Half of what is kept lies behind the word before, half in front of the next one: neither is cut into
            let half = min(wanted, silence.count) / 2, behind = min(wanted, silence.count) - half
            samples += sound.samples[silence.lowerBound..<(silence.lowerBound + half)]
            samples += [Float](repeating: 0, count: max(0, wanted - silence.count))
            samples += sound.samples[(silence.upperBound - behind)..<silence.upperBound]
        }
        samples += sound.samples[at...last]
        // The next piece brings `leadIn` with it
        let behind = max(0, longest - Int(leadIn * Double(sound.rate)))
        let own = sound.samples[(last + 1)...].prefix(behind)
        samples += own
        samples += [Float](repeating: 0, count: behind - own.count)
        return SpokenSound(samples: samples, rate: sound.rate)
    }

    static func loudness(_ samples: [Float]) -> Float {
        samples.isEmpty ? 0 : (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    /// Of what is spoken, without the silence in between
    static let wantedLoudness: Float = 0.14
    private static let ceiling: Float = 0.95
    /// Above this a peak is rounded off
    private static let knee: Float = 0.7
    private static let mostGain: Float = 12

    static func spokenLoudness(_ sound: SpokenSound) -> Float {
        let step = max(1, sound.rate / 50)
        let parts = stride(from: 0, to: max(1, sound.samples.count - step), by: step).map { loudness(Array(sound.samples[$0..<min($0 + step, sound.samples.count)])) }.filter { $0 > quiet }
        return parts.isEmpty ? 0 : (parts.reduce(0) { $0 + $1 * $1 } / Float(parts.count)).squareRoot()
    }

    /// The voice is quiet by itself. Louder for the street, and every sentence alike: one sharp peak used to keep a whole sentence
    /// up to 3 dB softer than the others (measured in a record of the user, 2027-01-02). Now only the peak itself gives way
    static func levelled(_ sound: SpokenSound) -> SpokenSound {
        let level = spokenLoudness(sound)
        guard level > 0 else { return sound }
        let gain = min(wantedLoudness / level, mostGain)
        let room = ceiling - knee
        return SpokenSound(samples: sound.samples.map { sample in
            let wanted = sample * gain, size = abs(wanted)
            guard size > knee else { return wanted }
            return (wanted < 0 ? -1 : 1) * (knee + room * tanh((size - knee) / room))
        }, rate: sound.rate)
    }

    /// 16 bit WAV
    static func wave(_ sound: SpokenSound) -> Data {
        var data = Data(capacity: 44 + sound.samples.count * 2)
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let size = UInt32(sound.samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); add(36 + size)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(sound.rate)); add(UInt32(sound.rate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(size)
        let whole = sound.samples.map { Int16(max(-1, min(1, $0)) * 32_767).littleEndian }
        whole.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }

    /// For the checks: at the recognition's rate, each new sample the mean of the old ones it covers
    static func resampled(_ sound: SpokenSound, to rate: Int) -> [Float] {
        let step = Double(sound.rate) / Double(rate)
        return (0..<Int(Double(sound.samples.count) / step)).map { index in
            let from = Int(Double(index) * step)
            let to = min(sound.samples.count, max(from + 1, Int(Double(index + 1) * step)))
            return sound.samples[from..<to].reduce(0, +) / Float(to - from)
        }
    }
}

/// Makes sentences into sound in the background, one after the other; what has to be heard now goes before what is only made
/// ahead. Without its files, without enough memory or
/// after a failure it answers nil, and the iPhone's own voice speaks instead.
final class NaturalVoice: @unchecked Sendable {
    final class Job: @unchecked Sendable {
        private let lock = NSLock()
        private var over = false
        func cancel() { lock.lock(); over = true; lock.unlock() }
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return over }
        private var early: Bool
        fileprivate init(ahead: Bool) { early = ahead }
        /// Made ahead, and now its turn has come
        func hurry() { lock.lock(); early = false; lock.unlock() }
        fileprivate var isAhead: Bool { lock.lock(); defer { lock.unlock() }; return early }
    }

    /// Behind the lock
    private var folder: String
    private let attemptsKey: String?
    private let work = DispatchQueue(label: "natural-voice", qos: .userInitiated)
    // Only touched on `work`
    private var engine: NaturalVoiceEngine?
    private var releaseToken = 0
    /// It has spoken since the app was started
    private var proven = false
    // Behind the lock
    private let lock = NSLock()
    private var broken = false
    private var report: (sound: TimeInterval, work: TimeInterval)?
    private var stays = false
    private var problem = ""
    private var waiting: [(job: Job, run: () -> Void)] = []

    /// While a book is read the voice is not given back in the pauses: afterwards there may be too little memory for it, and
    /// the iPhone's voice would suddenly read on (user, 2026-12-31)
    var staysLoaded: Bool {
        get { lock.lock(); defer { lock.unlock() }; return stays }
        set { lock.lock(); stays = newValue; lock.unlock(); if !newValue { work.async { [self] in releaseLater() } } }
    }

    /// Why it gave no sound the last time, for the conversation
    var lastProblem: String { lock.lock(); defer { lock.unlock() }; return problem }
    private func note(problem text: String) { lock.lock(); problem = text; lock.unlock() }

    /// About 330 MB are needed; less than this free and the iPhone could end the app
    private static let memoryNeeded = 450_000_000
    /// With this much left a warning of the iPhone is no reason to give the voice up: loading it again would need far more
    private static let memorySpare = 200_000_000

    /// The iPhone warns all apps when any of them needs memory. Seen at the end of a reading with 1810 MB free: the voice was
    /// given up, and the last sentence came from the iPhone's voice (user, 2026-12-31)
    static func givesBack(free: Int, staysLoaded: Bool) -> Bool { free <= (staysLoaded ? memorySpare : memoryNeeded) }
    /// The memory is given back when nothing was said for this long
    private static let idleSeconds: TimeInterval = 90
    /// The voice uses the two fast cores of the iPhone SE
    private static let threads: Int32 = 2

    /// - Parameter attemptsKey: where it is remembered that the app ended while the voice was loading or making its first sentence.
    ///   Twice in a row is no accident (memory): then the iPhone's voice speaks until the user switches it on again
    init(folder: String, attemptsKey: String? = nil) {
        self.folder = folder
        self.attemptsKey = attemptsKey
        broken = !NaturalVoiceEngine.isComplete(folder) || attempts >= Self.maxAttempts
    }

    private static let maxAttempts = 2
    private var attempts: Int {
        get { attemptsKey.map { UserDefaults.standard.integer(forKey: $0) } ?? 0 }
        set { if let attemptsKey { UserDefaults.standard.set(newValue, forKey: attemptsKey) } }
    }

    /// If the app does not survive this, the attempt stays on record
    private func risky<T>(_ step: () -> T) -> T {
        let before = attempts
        attempts = before + 1
        defer { attempts = before }
        return step()
    }

    /// The user switched the voice on (again)
    func retry() {
        attempts = 0
        lock.lock()
        broken = !NaturalVoiceEngine.isComplete(folder)
        lock.unlock()
    }

    /// The app ended while the voice was being opened
    var endedWhileOpening: Bool { attempts > 0 }

    /// The files are there now
    /// - Parameter isNew: just fetched: what went wrong with the old ones does not count
    func moveIn(_ folder: String, isNew: Bool) {
        if isNew { attempts = 0 }
        lock.lock()
        self.folder = folder
        broken = !NaturalVoiceEngine.isComplete(folder) || attempts >= Self.maxAttempts
        lock.unlock()
    }

    /// The files are there and still it could not be opened. On the main thread
    var onUnopened: (() -> Void)?

    /// The files are there and nothing has gone wrong since the app was started
    var isUsable: Bool { lock.lock(); defer { lock.unlock() }; return !broken }

    /// How long the last sentence was and how long it took to make – shown in Settings
    var lastReport: (sound: TimeInterval, work: TimeInterval)? { lock.lock(); defer { lock.unlock() }; return report }

    /// Load ahead, while the user is still speaking or Claude is still thinking
    func prepare() {
        guard isUsable else { return }
        work.async { [self] in
            _ = loaded()
            releaseLater()
        }
    }

    /// `done` runs on the main thread, with a WAV or nil; for a cancelled job it never runs
    /// - Parameters:
    ///   - pause: silence in front of it
    ///   - ahead: not needed yet; everything that is needed goes first (`Job.hurry`)
    @discardableResult
    func make(_ text: String, speed: Float, rest: TimeInterval? = nil, pause: TimeInterval = 0, voice: Int32 = NaturalVoiceEngine.voice, ahead: Bool = false, done: @escaping (Data?) -> Void) -> Job {
        let job = Job(ahead: ahead)
        lock.lock()
        waiting.append((job, { [self] in
            guard !job.isCancelled else { return }
            let start = Date()
            let sound = loaded().flatMap { engine in proven ? engine.speak(text, speed: speed, rest: rest, voice: voice) : risky { engine.speak(text, speed: speed, rest: rest, voice: voice) } }
            if sound != nil, !proven {
                proven = true
                attempts = 0
            }
            let taken = Date().timeIntervalSince(start)
            if sound != nil { note(problem: "") } // an old reason must not explain a later failure
            else if engine != nil { note(problem: "읽지 못한 글: \(text.prefix(Self.shownLetters))") }
            if let sound { note(sound: Double(sound.samples.count) / Double(sound.rate), work: taken) }
            let wave = sound.map { NaturalVoiceEngine.wave(NaturalVoiceEngine.delayed($0, by: pause)) }
            releaseLater()
            DispatchQueue.main.async { if !job.isCancelled { done(wave) } }
        }))
        lock.unlock()
        work.async { [self] in next()?() }
        return job
    }
    private static let shownLetters = 20

    private func next() -> (() -> Void)? {
        lock.lock()
        defer { lock.unlock() }
        waiting.removeAll { $0.job.isCancelled }
        guard !waiting.isEmpty else { return nil }
        return waiting.remove(at: waiting.firstIndex { !$0.job.isAhead } ?? 0).run
    }

    /// The iPhone is short of memory: give it back, unless enough is left
    func releaseWhenShort() {
        let free = Self.freeMemory
        guard Self.givesBack(free: free, staysLoaded: staysLoaded) else { return }
        note(problem: "메모리 경고, \(free / 1_000_000)MB 남음")
        release()
    }

    /// Give the memory back
    func release() {
        work.async { [self] in engine = nil }
    }

    private func note(sound: TimeInterval, work: TimeInterval) {
        lock.lock()
        report = (sound, work)
        lock.unlock()
    }

    private func loaded() -> NaturalVoiceEngine? {
        if let engine { return engine }
        guard isUsable else { return nil }
        guard Self.freeMemory > Self.memoryNeeded else {
            note(problem: "메모리 부족, \(Self.freeMemory / 1_000_000)MB 남음")
            return nil
        }
        lock.lock()
        let place = folder
        lock.unlock()
        engine = risky { NaturalVoiceEngine(folder: place, threads: Self.threads) }
        if engine == nil {
            lock.lock()
            broken = true
            lock.unlock()
            DispatchQueue.main.async { [weak self] in self?.onUnopened?() }
        }
        return engine
    }

    private func releaseLater() {
        releaseToken += 1
        let token = releaseToken
        work.asyncAfter(deadline: .now() + Self.idleSeconds) { [weak self] in
            guard let self, self.releaseToken == token, !self.staysLoaded else { return }
            self.engine = nil
        }
    }

    private static var freeMemory: Int {
        #if os(iOS)
        return os_proc_available_memory()
        #else
        return .max
        #endif
    }
}

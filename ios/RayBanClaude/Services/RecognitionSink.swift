import AVFoundation
import Speech

/// Passes the audio buffers of the continuous recording on to the currently active recognition.
/// Called from the audio thread – hence a lock instead of the main actor.
final class RecognitionSink: @unchecked Sendable {
    /// So much recording is kept while no recognition runs (a restart takes a fraction of a second; an answer
    /// spoken in between a few seconds)
    private static let maxHeldSeconds: Double = 20

    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var holding = false
    private var held: [AVAudioPCMBuffer] = []
    private var heldSeconds: Double = 0
    private var replayedSeconds: Double = 0
    private var lostSeconds: Double = 0
    /// Meeting: what the running recognition received since its last word. If it turns out to be deaf, the next
    /// recognition gets this recording again
    private static let maxUnansweredSeconds: Double = 15
    private var unanswered: [AVAudioPCMBuffer] = []
    private var unansweredSeconds: Double = 0
    private var loudSeconds: Double = 0

    /// Seconds of kept recording that reached a recognition, and seconds that had to be thrown away
    var counters: (replayed: Double, lost: Double) {
        lock.lock()
        defer { lock.unlock() }
        return (replayedSeconds, lostSeconds)
    }

    func resetCounters() {
        lock.lock()
        replayedSeconds = 0
        lostSeconds = 0
        loudSeconds = 0
        loudest = nil
        recent = nil
        lock.unlock()
    }

    private var lastBuffer: Date?
    private var loudest: Float?
    private var recent: Float?
    /// Every so-manieth sample is looked at for the level – enough to tell sound from silence
    private static let levelStride = 16

    /// Seconds since the microphone delivered its last buffer (nil: none yet)
    var secondsSinceLastBuffer: TimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        return lastBuffer.map { Date().timeIntervalSince($0) }
    }

    /// The loudest microphone level (0…1) since the counters were reset (nil: unknown)
    var loudestLevel: Float? {
        lock.lock()
        defer { lock.unlock() }
        return loudest
    }

    /// The loudest level since the last call
    func takeRecentLevel() -> Float? {
        lock.lock()
        defer { lock.unlock() }
        let level = recent
        recent = nil
        return level
    }

    /// The recording is being set up (again): the wait for its first buffer starts now
    func expectBuffers() {
        lock.lock()
        lastBuffer = Date()
        lock.unlock()
    }

    /// A sample from here on is at the limit: the sound was too loud for the microphone setting and is distorted
    private static let clipLevel: Float = 0.98
    private var sampled = 0
    private var clipped = 0
    private var squares: Double = 0
    private var format = ""

    /// What the microphone delivered since the last reset: share of samples at the limit (0…1), average loudness
    /// (0…1) and the format – tells a distorted or faint sound from a good one
    var soundStats: (clipped: Double, loudness: Double, format: String)? {
        lock.lock()
        defer { lock.unlock() }
        guard sampled > 0 else { return nil }
        return (Double(clipped) / Double(sampled), (squares / Double(sampled)).squareRoot(), format)
    }

    func resetSoundStats() {
        lock.lock()
        sampled = 0
        clipped = 0
        squares = 0
        lock.unlock()
    }

    private struct Measure {
        var peak: Float = 0
        var clipped = 0
        var count = 0
        var squares: Double = 0
    }

    private static func measure(_ buffer: AVAudioPCMBuffer) -> Measure? {
        guard let data = buffer.floatChannelData, buffer.frameLength > 0 else { return nil }
        let samples = UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))
        return stride(from: 0, to: samples.count, by: levelStride).reduce(into: Measure()) { measure, index in
            let value = abs(samples[index])
            measure.peak = max(measure.peak, value)
            measure.clipped += value >= clipLevel ? 1 : 0
            measure.count += 1
            measure.squares += Double(value) * Double(value)
        }
    }

    /// Meeting: keep the recording while no recognition is running, so the next one gets it
    func setHolding(_ on: Bool) {
        lock.lock()
        holding = on
        if !on {
            clearHeld()
            clearUnanswered()
        }
        lock.unlock()
    }

    /// The microphone or its format changed: the kept recording no longer fits
    func dropHeld() {
        lock.lock()
        clearHeld()
        clearUnanswered()
        lock.unlock()
    }

    /// Seconds of talk (level from `MeetingRecovery.loudLevel` on) the running recognition received without a word
    var loudUnansweredSeconds: Double {
        lock.lock()
        defer { lock.unlock() }
        return loudSeconds
    }

    /// The running recognition delivered a word: it has heard what it received so far
    func heardText() {
        lock.lock()
        clearUnanswered()
        lock.unlock()
    }

    /// The running recognition is given up as deaf: what it received without a word goes to the next one
    func keepUnanswered() {
        lock.lock()
        held = unanswered + held
        heldSeconds += unansweredSeconds
        unanswered = []
        unansweredSeconds = 0
        loudSeconds = 0
        lock.unlock()
    }

    private func clearUnanswered() {
        unanswered = []
        unansweredSeconds = 0
        loudSeconds = 0
    }

    /// - Parameter replayHeld: Hand the kept recording to this recognition first (otherwise it is thrown away)
    func set(_ request: SFSpeechAudioBufferRecognitionRequest?, replayHeld: Bool = false) {
        lock.lock()
        self.request = request
        if let request {
            // A recording of another format than the first kept one cannot go into the same recognition
            if let format = held.first?.format, held.contains(where: { $0.format != format }) { clearHeld() }
            if replayHeld {
                held.forEach { request.append($0) }
                replayedSeconds += heldSeconds
                heldSeconds = 0
                held = []
            }
            clearHeld()
            clearUnanswered()
        }
        lock.unlock()
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        let measure = Self.measure(buffer)
        let level = measure?.peak
        lock.lock()
        defer { lock.unlock() }
        lastBuffer = Date()
        if let measure {
            sampled += measure.count
            clipped += measure.clipped
            squares += measure.squares
            format = "\(Int(buffer.format.sampleRate)) Hz, \(buffer.format.channelCount) ch"
        }
        if let level {
            loudest = max(loudest ?? 0, level)
            recent = max(recent ?? 0, level)
        }
        if let request {
            request.append(buffer)
            guard holding else { return }
            if let level, level >= MeetingRecovery.loudLevel { loudSeconds += Self.seconds(buffer) }
            guard let copy = Self.copy(buffer) else { return }
            unanswered.append(copy)
            unansweredSeconds += Self.seconds(copy)
            while unansweredSeconds > Self.maxUnansweredSeconds, let oldest = unanswered.first {
                unansweredSeconds -= Self.seconds(oldest)
                unanswered.removeFirst()
            }
            return
        }
        guard holding, let copy = Self.copy(buffer) else { return }
        // Another format than before (microphone changed): start over
        if let first = held.first, first.format != copy.format { clearHeld() }
        held.append(copy)
        heldSeconds += Self.seconds(copy)
        while heldSeconds > Self.maxHeldSeconds, let oldest = held.first {
            let seconds = Self.seconds(oldest)
            heldSeconds -= seconds
            lostSeconds += seconds
            held.removeFirst()
        }
    }

    private func clearHeld() {
        lostSeconds += heldSeconds
        held = []
        heldSeconds = 0
    }

    private static func seconds(_ buffer: AVAudioPCMBuffer) -> Double {
        let rate = buffer.format.sampleRate
        return rate > 0 ? Double(buffer.frameLength) / rate : 0
    }

    /// The recording hands out its buffers only for the moment of the call – what is kept is a copy
    private static func copy(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.frameLength > 0,
              let copy = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: buffer.frameLength) else { return nil }
        copy.frameLength = buffer.frameLength
        let source = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let target = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, target) {
            guard let fromData = from.mData, let toData = to.mData else { continue }
            memcpy(toData, fromData, Int(min(from.mDataByteSize, to.mDataByteSize)))
        }
        return copy
    }
}

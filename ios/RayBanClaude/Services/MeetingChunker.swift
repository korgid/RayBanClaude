import Foundation

/// Cuts the room's sound (16 kHz, one channel) into pieces for the meeting's own recognition (`MeetingTranscriber`),
/// which takes a whole piece at a time. A piece ends at the first pause once it is long enough, and at the latest
/// after `maxSeconds`, then at its quietest moment. Nothing is thrown away: a detector for "is somebody speaking"
/// lost two thirds of the words when music played under the talk (measured 2026-12-24).
struct MeetingChunker {
    static let rate = 16_000
    /// The sound is looked at in steps of a tenth of a second
    static let frame = 1_600
    static let minSeconds: Double = 4
    static let maxSeconds: Double = 12
    /// A pause: this many steps in a row far below the piece's average
    static let pauseFrames = 4
    static let pauseRatio: Float = 0.12
    /// What is left at the end of a meeting is still written down when it is at least this long
    static let minTailSeconds: Double = 0.5
    /// Below this average level a piece is silence: not worth the work, and the recognition invents words for it
    static let silence: Float = 0.002

    /// Another language is being interpreted: shorter pieces, so that the Korean follows the speaker sooner.
    /// Measured on English in a room: 21 % wrong words with 4-12 s, 25 % with 3-8 s, 31 % with 2-6 s.
    static let quickMinSeconds: Double = 3
    static let quickMaxSeconds: Double = 8
    var quick = false

    /// Only a word is expected ("네", "아니"): it is written down as soon as it is over. Measured with spoken samples in a
    /// simulated room, 2026-12-31: 47 of 48 short answers right, within half a second of their end.
    static let answerMinSeconds: Double = 0.6
    static let answerMaxSeconds: Double = 3
    var answers = false

    /// Something is said into the reading of a book: a whole question, handed over soon after its end
    static let talkMinSeconds: Double = 0.8
    static let talkMaxSeconds: Double = 8
    var talk = false

    private var shortest: Double { talk ? Self.talkMinSeconds : answers ? Self.answerMinSeconds : quick ? Self.quickMinSeconds : Self.minSeconds }
    private var longest: Double { talk ? Self.talkMaxSeconds : answers ? Self.answerMaxSeconds : quick ? Self.quickMaxSeconds : Self.maxSeconds }
    private var minFrames: Int { Int(shortest * Double(Self.rate)) / Self.frame }
    private var maxFrames: Int { Int(longest * Double(Self.rate)) / Self.frame }

    private var samples: [Float] = []
    /// Energy of every complete step of `samples`
    private var energies: [Float] = []

    /// Seconds of sound waiting in the piece that is still growing
    var pendingSeconds: Double { Double(samples.count) / Double(Self.rate) }

    /// - Returns: the pieces that became complete with this sound
    mutating func add(_ new: [Float]) -> [[Float]] {
        samples.append(contentsOf: new)
        var pieces: [[Float]] = []
        while samples.count - energies.count * Self.frame >= Self.frame {
            let start = energies.count * Self.frame
            let energy = samples[start..<start + Self.frame].reduce(Float(0)) { $0 + $1 * $1 } / Float(Self.frame)
            energies.append(energy)
            let count = energies.count
            if count >= minFrames {
                let mean = energies.reduce(0, +) / Float(count)
                if let loudest = energies.suffix(Self.pauseFrames).max(), loudest < Self.pauseRatio * mean {
                    // In the middle of the pause
                    pieces.append(cut(frames: count - Self.pauseFrames / 2))
                    continue
                }
            }
            if count >= maxFrames {
                let half = count / 2
                let quietest = energies[half...].enumerated().min { $0.element < $1.element }?.offset ?? (count - half - 1)
                pieces.append(cut(frames: half + quietest + 1))
            }
        }
        return pieces
    }

    /// The rest at the end of the listening
    mutating func flush() -> [Float]? {
        let rest = samples
        samples = []
        energies = []
        return Double(rest.count) / Double(Self.rate) >= Self.minTailSeconds ? rest : nil
    }

    mutating func reset() {
        samples = []
        energies = []
    }

    private mutating func cut(frames: Int) -> [Float] {
        let end = frames * Self.frame
        let piece = Array(samples[..<end])
        samples.removeFirst(end)
        energies.removeFirst(frames)
        return piece
    }

    /// Average level of a piece (0…1)
    static func loudness(_ piece: [Float]) -> Float {
        guard !piece.isEmpty else { return 0 }
        return (piece.reduce(Float(0)) { $0 + $1 * $1 } / Float(piece.count)).squareRoot()
    }

    static func isSilence(_ piece: [Float]) -> Bool { loudness(piece) < silence }

    /// The recognition answers music or noise with a single syllable ("그."). That is no talk.
    static func isTalk(_ text: String) -> Bool {
        text.filter { $0.isLetter || $0.isNumber }.count >= minLetters
    }

    private static let minLetters = 2

    /// The recognition's text as it is handed on: its marks for language, mood and sound events removed
    static func clean(_ text: String) -> String {
        var result = ""
        var inTag = false
        text.forEach { character in
            if character == "<" { inTag = true } else if character == ">" { inTag = false } else if !inTag { result.append(character) }
        }
        return result.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}

/// Somebody near the iPhone begins to speak: known long before the words are (user, 2027-01-01: "듣고 있는지 알 수가 없어").
/// Only the sound is looked at: clearly louder than the room, and with the even vibration of a voice, which a page being
/// turned does not have. Only used while nothing of the app's own can be heard by the microphone.
struct VoiceOnset {
    enum Event: Equatable {
        case began
        /// Quiet again; for so many seconds there was a voice
        case ended(seconds: Double)
    }

    /// So many of the last steps of a tenth of a second have a voice: it has begun
    private static let needed = 3
    private static let window = 4
    /// So many without one: it is over
    private static let quietSteps = 6
    private static let lowestLevel: Float = 0.003
    private static let aboveRoom: Float = 3
    private static let even: Float = 0.5
    /// The room's level follows slowly upwards and at once downwards
    private static let rise: Float = 1.005
    private static let lowestRoom: Float = 0.0005
    private static let louderAfterMistake: Float = 1.5
    private static let highestDemand: Float = 4
    /// Every second sample is enough: 8 kHz, and voices from 80 to 400 Hz
    private static let stride = 2
    private static let lags = 20...100

    private var rest: [Float] = []
    private var recent: [Bool] = []
    private var quiet = 0
    private var voiced = 0
    private var room: Float = 0.002
    private var demand: Float = 1
    private(set) var isVoice = false

    mutating func reset() {
        rest = []
        recent = []
        quiet = 0
        voiced = 0
        isVoice = false
    }

    /// It was nobody who meant the app: louder next time
    mutating func wasMistaken() { demand = min(demand * Self.louderAfterMistake, Self.highestDemand) }
    mutating func wasRight() { demand = 1 }

    mutating func add(_ new: [Float]) -> [Event] {
        rest.append(contentsOf: new)
        var events: [Event] = []
        while rest.count >= MeetingChunker.frame {
            let step = Array(rest[..<MeetingChunker.frame])
            rest.removeFirst(MeetingChunker.frame)
            if let event = look(at: step) { events.append(event) }
        }
        return events
    }

    private mutating func look(at step: [Float]) -> Event? {
        let level = MeetingChunker.loudness(step)
        let isLoud = level > max(Self.lowestLevel, room * Self.aboveRoom) * demand
        room = max(Self.lowestRoom, min(room * Self.rise, level))
        let hasVoice = isLoud && Self.evenness(step) > Self.even
        recent = Array((recent + [hasVoice]).suffix(Self.window))
        if isVoice {
            if hasVoice { voiced += 1 }
            quiet = hasVoice ? 0 : quiet + 1
            guard quiet >= Self.quietSteps else { return nil }
            let seconds = Double(voiced * MeetingChunker.frame) / Double(MeetingChunker.rate)
            let left = rest
            reset()
            rest = left
            return .ended(seconds: seconds)
        }
        guard recent.filter({ $0 }).count >= Self.needed else { return nil }
        isVoice = true
        voiced = Self.needed
        quiet = 0
        return .began
    }

    /// 1: the sound repeats itself exactly at the pitch of a voice, 0: it does not at all
    static func evenness(_ step: [Float]) -> Float {
        let thin = Swift.stride(from: 0, to: step.count, by: stride).map { step[$0] }
        let middle = thin.reduce(0, +) / Float(max(thin.count, 1))
        let wave = thin.map { $0 - middle }
        return lags.map { lag -> Float in
            var (product, first, second): (Float, Float, Float) = (0, 0, 0)
            (0..<max(wave.count - lag, 0)).forEach { at in
                product += wave[at] * wave[at + lag]
                first += wave[at] * wave[at]
                second += wave[at + lag] * wave[at + lag]
            }
            let size = (first * second).squareRoot()
            return size > 0 ? product / size : 0
        }.max() ?? 0
    }
}

/// What the meeting's own recognition did, for the line at the end of the meeting. Counted under the listener's lock.
struct MeetingEngineCounts: Equatable {
    var pieces = 0
    var silent = 0
    var withText = 0
    var letters = 0
    /// Seconds of sound written down, and seconds the writing took
    var heardSeconds: Double = 0
    var workSeconds: Double = 0
    var slowestPiece: Double = 0
    /// Pieces that had to be left out because the writing could not keep up
    var skipped = 0
    /// Seconds of talk in a row that came back without a word
    var loudWithoutText: Double = 0

    static let deafAfter: Double = 45
    /// Somebody is talking and nothing is written down
    var isDeaf: Bool { loudWithoutText >= Self.deafAfter }
    /// Talk counts from this level on
    static let talkLevel: Float = 0.01

    mutating func note(seconds: Double, loudness: Float, work: Double, text: String) {
        pieces += 1
        heardSeconds += seconds
        workSeconds += work
        slowestPiece = max(slowestPiece, work)
        if MeetingChunker.isTalk(text) {
            withText += 1
            letters += text.filter { $0.isLetter || $0.isNumber }.count
            loudWithoutText = 0
        } else if loudness >= Self.talkLevel {
            loudWithoutText += seconds
        }
    }
}

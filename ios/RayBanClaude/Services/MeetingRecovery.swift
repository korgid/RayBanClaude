import Foundation

/// Decides what to do when the meeting's recognition stays without words. Reported on the device: the microphone
/// delivered loud sound for a minute, and the recognition returned neither a word nor an error – with any
/// settings. Nobody can tell from the outside why a recognition is deaf, so the app works its way down: first the
/// plain settings (no dictation hint, no meeting vocabulary), then one way after the other of handing the
/// microphone's sound to the recognition (`MeetingSound`).
struct MeetingRecovery {
    enum Step: Equatable {
        case wait
        /// A fresh recognition with the settings as they are
        case restart
        /// A fresh recognition with the plain settings; they stay for the rest of the meeting
        case restartPlain
        /// The next way of handing the microphone's sound to the recognition
        case nextSound
    }

    /// A microphone level from here on counts as "somebody is talking" (0…1; a quiet room stays below 0.01)
    static let loudLevel: Float = 0.03
    /// So many seconds of talk without a single word are enough for the first step …
    static let firstPatience: Double = 8
    /// … each way of preparing the sound then gets this long …
    static let turnPatience: Double = 16
    /// … and once all had their turn, every further step waits twice as long, up to here (music or noise must
    /// not restart all the time)
    static let maxPatience: Double = 60
    /// Without any result for this long a recognition is replaced even in a quiet room
    static let quietPatience: Double = 25
    /// The user is told once the recognition has stayed deaf through this many steps
    static let missesToTell = 3

    /// The plain settings are in use
    private(set) var plain = false
    /// Steps taken in a row for "talk but no words"
    private(set) var misses = 0

    /// Seconds of talk without a word that the next step waits for
    var patience: Double {
        guard misses > 0 else { return Self.firstPatience }
        // Every way of preparing the sound gets the same short turn once; only after that the waits grow
        let beyond = max(0, misses - MeetingSound.allCases.count)
        return min(Self.turnPatience * pow(2, Double(beyond)), Self.maxPatience)
    }

    /// The recognition stayed deaf long enough that the user should know
    var isDeaf: Bool { misses >= Self.missesToTell }

    /// - Parameter loudSeconds: Seconds of talk the running recognition received without answering with a word
    /// - Parameter secondsSinceResult: Seconds since the recognition started or last reported anything
    mutating func check(loudSeconds: Double, secondsSinceResult: Double) -> Step {
        let overdue = secondsSinceResult > Self.quietPatience
        // A recognition that reports nothing at all is replaced after `quietPatience` anyway – if there was talk
        // in that time, that counts as deaf too (otherwise the longer waits would never be reached)
        guard loudSeconds >= patience || (overdue && loudSeconds >= Self.firstPatience) else {
            return overdue ? .restart : .wait
        }
        misses += 1
        guard plain else {
            plain = true
            return .restartPlain
        }
        return .nextSound
    }

    /// A word arrived: the recognition works
    mutating func heardText() {
        misses = 0
    }
}

/// How the microphone's sound is handed to the meeting's recognition. Measured on the device: the recognizer wrote
/// down a sentence the iPhone had synthesized, and returned nothing for the microphone's sound, although that came
/// in at a normal level and undistorted (48 kHz, as the iPhone microphone delivers it). Spoken commands, which do
/// work, come from the glasses at 16 kHz. Which of the differences matters cannot be told from the outside, so a
/// deaf recognition tries the ways in turn, and the one that brought words is used first the next time.
enum MeetingSound: Int, CaseIterable {
    /// Converted to 16 kHz mono – the form in which spoken commands reach the recognition
    case voice
    /// The same, and quiet sound raised to the level of a voice close to the microphone
    case voiceLevelled
    /// As the microphone delivers it, but every piece as a copy of its own (the recording reuses its memory)
    case copy
    /// As the microphone delivers it
    case direct

    /// So many answers with text are needed before a way counts as working (a single stray one is no proof)
    static let textsToTrust = 3

    var next: MeetingSound {
        MeetingSound(rawValue: (rawValue + 1) % Self.allCases.count) ?? .voice
    }

    var english: String {
        switch self {
        case .voice: return "16 kHz"
        case .voiceLevelled: return "16 kHz, levelled"
        case .copy: return "48 kHz copy"
        case .direct: return "as delivered"
        }
    }

    var korean: String {
        switch self {
        case .voice: return "16kHz 변환"
        case .voiceLevelled: return "16kHz 변환+음량 보정"
        case .copy: return "원래 형식 복사본"
        case .direct: return "원래 형식 그대로"
        }
    }
}

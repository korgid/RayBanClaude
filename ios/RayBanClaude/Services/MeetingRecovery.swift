import Foundation

/// Decides what to do when the meeting's recognition stays without words. Reported on the device: the microphone
/// delivered loud sound for a minute, and the recognition returned neither a word nor an error – with any
/// settings. Nobody can tell from the outside why a recognition is deaf, so the app works its way down: first the
/// plain settings (no dictation hint, no meeting vocabulary), then one way after the other of how the iPhone
/// prepares the microphone's sound (`MeetingSound`), each with a fresh recording and recognizer.
struct MeetingRecovery {
    enum Step: Equatable {
        case wait
        /// A fresh recognition with the settings as they are
        case restart
        /// A fresh recognition with the plain settings; they stay for the rest of the meeting
        case restartPlain
        /// The next way of preparing the microphone's sound, with a fresh recording and recognizer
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

/// How the iPhone prepares the microphone's sound for the meeting. Which one the recognition can work with is not
/// known beforehand (it differs with the room, the distance and the loudness), so a deaf recognition tries them
/// in turn, and the one that brought words is used first the next time.
enum MeetingSound: Int, CaseIterable {
    /// The iPhone's usual processing (levels the loudness)
    case standard
    /// No processing at all – nothing is boosted, so a loud source is not driven into distortion
    case unprocessed
    /// The processing for video recordings: made for sound from further away
    case farField
    /// The processing for spoken content
    case spoken

    /// So many answers with text are needed before a way counts as working (a single stray one is no proof)
    static let textsToTrust = 3

    var next: MeetingSound {
        MeetingSound(rawValue: (rawValue + 1) % Self.allCases.count) ?? .standard
    }

    var english: String {
        switch self {
        case .standard: return "standard"
        case .unprocessed: return "unprocessed"
        case .farField: return "far field"
        case .spoken: return "spoken"
        }
    }

    var korean: String {
        switch self {
        case .standard: return "표준"
        case .unprocessed: return "가공 없음"
        case .farField: return "먼 소리용"
        case .spoken: return "말소리용"
        }
    }
}

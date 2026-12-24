import Foundation

/// Decides what to do when the meeting's recognition stays without words. Reported on the device: the microphone
/// delivered loud sound for a minute, and the recognition returned neither a word nor an error. Nobody can tell
/// from the outside why a recognition is deaf, so the app works its way down: first the plain settings (no
/// dictation hint, no meeting vocabulary), then a fresh recording, then fresh recognitions at growing intervals.
struct MeetingRecovery {
    enum Step: Equatable {
        case wait
        /// A fresh recognition with the settings as they are
        case restart
        /// A fresh recognition with the plain settings; they stay for the rest of the meeting
        case restartPlain
        /// The recording itself is set up again
        case rebuild
    }

    /// A microphone level from here on counts as "somebody is talking" (0…1; a quiet room stays below 0.01)
    static let loudLevel: Float = 0.03
    /// So many seconds of talk without a single word are enough for the first step …
    static let firstPatience: Double = 8
    /// … and every further step waits twice as long, up to here (music or noise must not restart all the time)
    static let maxPatience: Double = 60
    /// Without any result for this long a recognition is replaced even in a quiet room
    static let quietPatience: Double = 25
    /// The user is told once the recognition has stayed deaf through this many steps
    static let missesToTell = 3
    private static let rebuildAtMiss = 2

    /// The plain settings are in use
    private(set) var plain = false
    /// Steps taken in a row for "talk but no words"
    private(set) var misses = 0

    /// Seconds of talk without a word that the next step waits for
    var patience: Double {
        min(Self.firstPatience * pow(2, Double(misses)), Self.maxPatience)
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
        return misses == Self.rebuildAtMiss ? .rebuild : .restart
    }

    /// A word arrived: the recognition works
    mutating func heardText() {
        misses = 0
    }
}

/// The long-speech transcriber reports a phrase again and again while it is spoken, and once more when it is
/// complete. When the app has to hand over what it has in the middle of a phrase (a command, a fresh start), the
/// rest of that phrase must not come a second time: it is left out until the phrase is complete.
struct PhraseGate {
    /// A phrase that never completes must not silence the meeting: after this long the next report counts again
    static let maxDropSeconds: Double = 8

    private var open = false
    private var droppingSince: Date?

    /// The app handed over what it had and starts over
    mutating func interrupted(now: Date) {
        droppingSince = open ? now : nil
    }

    /// - Parameter listening: The meeting is being listened to right now (not a command, not the app speaking)
    /// - Returns: Whether this report is to be used
    mutating func admit(isFinal: Bool, listening: Bool, now: Date) -> Bool {
        open = !isFinal
        guard listening else {
            // Reports from before the interruption: the rest of that phrase is left out as well
            droppingSince = isFinal ? nil : now
            return false
        }
        guard let since = droppingSince else { return true }
        if isFinal || now.timeIntervalSince(since) > Self.maxDropSeconds {
            droppingSince = nil
            return !isFinal
        }
        return false
    }
}

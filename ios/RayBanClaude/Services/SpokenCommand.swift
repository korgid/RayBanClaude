import Foundation

/// The words of one spoken question. The user may pause to think: the recognition sometimes begins a new text after
/// a pause and forgets what it had before – those words are kept here.
struct SpokenCommand {
    private var kept: String
    private var current = ""
    private var changedAt: Date
    /// After a gap this long a text with another beginning is a new one, not a correction
    private static let gap: TimeInterval = 0.8

    init(prefix: String = "", at now: Date = Date()) {
        kept = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        changedAt = now
    }

    var text: String { [kept, current].filter { !$0.isEmpty }.joined(separator: " ") }

    /// How long no new word has come
    func quiet(at now: Date = Date()) -> TimeInterval { now.timeIntervalSince(changedAt) }

    mutating func update(_ heard: String, at now: Date = Date()) {
        let next = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty result at the end takes nothing back
        guard !next.isEmpty, next != current else { return }
        if startsOver(next, at: now) { kept = text }
        current = next
        changedAt = now
    }

    private func startsOver(_ next: String, at now: Date) -> Bool {
        guard let before = current.first, let after = next.first, before != after else { return false }
        return next.count < current.count || quiet(at: now) >= Self.gap
    }
}

/// How long the app waits for the first word. The recognition gives up on its own after a few seconds of silence, the
/// sound moves between devices, the microphone is not ready at once: none of that may shorten the wait.
struct ListeningWait: Equatable {
    static let standard: TimeInterval = 20
    /// Offered in Settings
    static let choices: [TimeInterval] = [10, 20, 30]
    /// Music or another app was interrupted: it comes back after this long at the latest
    static let whileOthersWait: TimeInterval = 15
    /// After the sound moved to another device the user has at least this long
    static let afterMove: TimeInterval = 5
    /// A microphone that does not open at all is given up after this long
    static let microphoneOpensWithin: TimeInterval = 6
    /// Less than this is not worth another recognition
    private static let shortest: TimeInterval = 0.5

    let length: TimeInterval
    let startedAt: Date
    private(set) var deadline: Date

    init(_ length: TimeInterval, at now: Date = Date()) {
        self.length = length
        startedAt = now
        deadline = now.addingTimeInterval(length)
    }

    func left(at now: Date = Date()) -> TimeInterval { deadline.timeIntervalSince(now) }
    func goesOn(at now: Date = Date()) -> Bool { left(at: now) > Self.shortest }
    func waited(at now: Date = Date()) -> TimeInterval { now.timeIntervalSince(startedAt) }

    /// The sound has reached its device: only now can the user be heard, so the full time counts from here
    mutating func restart(at now: Date = Date()) { deadline = now.addingTimeInterval(length) }

    mutating func moved(at now: Date = Date()) { deadline = max(deadline, now.addingTimeInterval(Self.afterMove)) }

    /// A stored value that is no longer offered counts as the standard
    static func offered(_ stored: TimeInterval?) -> TimeInterval { stored.flatMap { choices.contains($0) ? $0 : nil } ?? standard }
}

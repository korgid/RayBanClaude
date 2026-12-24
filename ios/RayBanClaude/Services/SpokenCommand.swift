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

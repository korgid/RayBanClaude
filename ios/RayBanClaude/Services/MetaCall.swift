import Foundation

/// "Hey Meta" heard by this app: the glasses' microphone belongs to one side at a time, so while this app listens Meta AI
/// hears nothing (seen by the user, 2026-12-26). Such words are never a question for this app – it lets go at once.
/// Checks: ios/Checks/MetaCall.
enum MetaCall {
    /// As the recognition writes it, also misheard
    private static let greetings: Set<String> = ["헤이", "해이", "헤에이", "에이", "헤", "헤이요", "hey", "hei", "hay", "ey"]
    private static let names: Set<String> = ["메타", "매타", "멧타", "메따", "매따", "메타야", "매타야", "meta", "metta"]

    /// Helps the recognition to write these words instead of similar ones
    static let hints = ["헤이 메타", "Hey Meta"]

    /// Whole words only: "헤이 메타버스가 뭐야" and "메타 주가 알려 줘" are questions
    static func isHeard(in text: String) -> Bool {
        let words = text.precomposedStringWithCanonicalMapping.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        return words.contains(where: isWrittenTogether) || zip(words, words.dropFirst()).contains { greetings.contains($0) && names.contains($1) }
    }

    private static func isWrittenTogether(_ word: String) -> Bool {
        greetings.contains { word.hasPrefix($0) && names.contains(String(word.dropFirst($0.count))) }
    }
}

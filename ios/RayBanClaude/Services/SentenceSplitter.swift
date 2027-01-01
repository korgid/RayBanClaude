import Foundation

/// Cuts a growing answer text into complete sentences so each can be spoken as soon as it has arrived.
enum SentenceSplitter {
    private static let terminators: Set<Character> = [".", "!", "?", "。", "！", "？"]
    /// Shorter pieces ("네.", "1.") stay attached to the next sentence
    private static let minLength = 6

    /// Removes the complete sentences from the start of `buffer` and returns them; an unfinished rest stays.
    /// A sentence ends at a line break, or at . ! ? followed by a space ("3.5" is not an end).
    static func takeSentences(from buffer: inout String) -> [String] {
        let characters = Array(buffer)
        var sentences: [String] = []
        var start = 0
        for index in characters.indices {
            let character = characters[index]
            let next = index + 1 < characters.count ? characters[index + 1] : nil
            let isEnd = character.isNewline || (terminators.contains(character) && next?.isWhitespace == true)
            // "12. 25.", "1. 첫째": the point belongs to the figure
            guard isEnd, character != "." || index == 0 || !characters[index - 1].isNumber else { continue }
            let piece = String(characters[start...index]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard piece.count >= minLength else { continue }
            sentences.append(piece)
            start = index + 1
        }
        buffer = String(characters[start...])
        return sentences
    }
}

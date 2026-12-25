import Foundation

/// What a KakaoTalk message to the user's own chat ("나와의 채팅") looks like. Kakao takes 200 characters per message,
/// so a longer text becomes several numbered ones.
enum KakaoTalkPlanner {
    /// Kakao's limit for the text of the default text template
    static let maxLetters = 200
    /// More would flood the chat; Claude is told to shorten the text instead. 800 characters always fit.
    static let maxPieces = 7
    /// Room for "(1/7) "
    private static let numberLetters = 6

    /// The text as one or more messages, in order; empty when there is nothing to send, nil when it is too long
    static func pieces(of text: String) -> [String]? {
        let plain = tidy(text)
        guard !plain.isEmpty else { return [] }
        if length(plain) <= maxLetters { return [plain] }
        var rest = Substring(plain)
        var found: [String] = []
        while !rest.isEmpty {
            guard found.count < maxPieces else { return nil }
            let cut = end(of: rest)
            found.append(withoutLastDot(rest[..<cut].trimmingCharacters(in: .whitespacesAndNewlines)))
            rest = rest[cut...].drop { $0.isWhitespace }
        }
        return found.enumerated().map { "(\($0.offset + 1)/\(found.count)) \($0.element)" }
    }

    /// Kakao does not say how it counts; UTF-16 is the longest way, so a piece is never too long
    static func length(_ text: some StringProtocol) -> Int { text.utf16.count }

    /// Where a piece ends: after a line, else after a sentence, else after a word, else in the middle of a long word
    private static func end(of text: Substring) -> Substring.Index {
        let room = maxLetters - numberLetters
        guard length(text) > room else { return text.endIndex }
        var limit = text.startIndex
        var used = 0
        while limit < text.endIndex {
            used += text[limit].utf16.count
            guard used <= room else { break }
            limit = text.index(after: limit)
        }
        // One emoji longer than a whole message does not exist in practice; never stand still
        guard limit > text.startIndex else { return text.index(after: limit) }
        let head = text[..<limit]
        // Not too early: a short first line must not leave most of the message empty
        let earliest = text.index(text.startIndex, offsetBy: head.count * 3 / 5)
        let late = head[earliest...]
        if let line = late.lastIndex(where: \.isNewline) { return text.index(after: line) }
        let sentence = late.indices.last { index in
            guard ".?!。".contains(head[index]) else { return false }
            let next = head.index(after: index)
            return next < head.endIndex && head[next].isWhitespace
        }
        if let sentence { return text.index(after: sentence) }
        if text[limit].isWhitespace { return limit }
        if let word = late.lastIndex(where: \.isWhitespace) { return word }
        return limit
    }

    /// "태어났어요." -> "태어났어요": KakaoTalk breaks a full line anywhere, and the dot alone landed in a line of its own.
    /// Only after a Korean letter: "1.", "3.5." or "..." stay.
    private static func withoutLastDot(_ line: String) -> String {
        guard line.last == ".", let before = line.dropLast().last, ("가"..."힣").contains(before) else { return line }
        return String(line.dropLast())
    }

    /// Without Markdown marks and empty lines: KakaoTalk shows them as they are
    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: .newlines)
            .map { line in
                line.replacingOccurrences(of: "**", with: "")
                    // Example: "## 회의 요약" – https://regex101.com/?regex=%5E%5Cs*%23%7B1%2C6%7D%5Cs%2B
                    .replacingOccurrences(of: "^\\s*#{1,6}\\s+", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
            .map(withoutLastDot)
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// "이거 카톡으로 보내 줘": usually the photo that was just explained. The camera does not come on by itself for it;
    /// Claude takes a photo when there is none in the conversation.
    static func asksToSend(_ text: String) -> Bool {
        let compact = text.lowercased().filter { $0.isLetter || $0.isNumber }
        return ["카톡", "카카오톡", "kakaotalk"].contains { compact.contains($0) }
            && ["보내", "전송", "남겨", "send"].contains { compact.contains($0) }
    }
}

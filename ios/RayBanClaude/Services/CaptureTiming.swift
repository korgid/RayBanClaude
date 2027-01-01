import Foundation

/// Photo timing: “in 3 seconds”, “after a countdown”, “3초 뒤에 찍어 줘” → the app counts down aloud
/// (“삼, 이, 일, 찰칵”) and only then takes the photo. Without such a phrase the photo is taken at once.
enum CaptureTiming {
    static let maxDelay = 10
    static let defaultCountdown = 3

    private static let koreanDigits: [Character: Int] = [
        "일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "칠": 7, "팔": 8, "구": 9, "십": 10,
    ]
    private static let koreanSpoken = ["일", "이", "삼", "사", "오", "육", "칠", "팔", "구", "십"]

    /// “3초 뒤”, “5 초 후에”, “3초 있다가”, “in 3 seconds”, “after 5 seconds”, “3-second countdown”
    /// Example: “3초 뒤에 내가 보는 장면 알려 줘” → 3
    private static let digitPatterns = [
        #"(\d{1,2})\s*초\s*(?:뒤|후|있다|이따|세고|카운트|타이머)"#,
        #"(?:in|after)\s+(\d{1,2})\s*(?:seconds?|secs?)"#,
        #"(\d{1,2})[\s-]*(?:seconds?|secs?)\s*(?:countdown|timer|delay|later)"#,
    ]
    /// “삼 초 뒤”, “오초 후”, “십오 초 뒤”
    private static let koreanWordPattern = #"([일이삼사오육칠팔구십]+)\s*초\s*(?:뒤|후|있다|이따|세고|카운트|타이머)"#
    /// A countdown without a number
    private static let countdownWords = ["카운트다운", "카운트 다운", "하나 둘 셋", "하나둘셋", "countdown", "count down"]

    /// Seconds to count down before the photo, or nil = take it right away
    static func delay(in text: String) -> Int? {
        let lowered = text.lowercased()
        for pattern in digitPatterns {
            if let value = firstGroup(pattern, in: lowered).flatMap({ Int($0) }), value > 0 {
                return min(value, maxDelay)
            }
        }
        if let word = firstGroup(koreanWordPattern, in: lowered), let value = number(word) {
            return min(value, maxDelay)
        }
        return countdownWords.contains { lowered.contains($0) } ? defaultCountdown : nil
    }

    /// "오" → 5, "십오" → 15, "삼십" → 30
    private static func number(_ word: String) -> Int? {
        let digits = word.compactMap { koreanDigits[$0] }
        guard let ten = digits.firstIndex(of: 10) else { return digits.count == 1 ? digits[0] : nil }
        return (ten == 0 ? 1 : digits[ten - 1]) * 10 + (ten + 1 < digits.count ? digits[ten + 1] : 0)
    }

    /// The number as it is spoken in the countdown
    static func spoken(_ number: Int, korean: Bool) -> String {
        guard korean, (1...koreanSpoken.count).contains(number) else { return String(number) }
        return koreanSpoken[number - 1]
    }

    static func shutterWord(korean: Bool) -> String { korean ? "찰칵" : "Click" }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}

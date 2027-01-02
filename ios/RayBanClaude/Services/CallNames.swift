import Foundation

/// The two names the user calls: this app and the Claude app. The user changes them in Settings whenever they like;
/// what the app understands, says and opens follows. What Siri listens for is the name of the shortcut in the
/// Shortcuts app - no app can change that one, so Settings leads there. Checks: ios/Checks/Handoff.
struct CallNames: Equatable {
    static let defaultOwn = "민자"
    static let defaultClaude = "동구"
    static let longest = 10

    /// In use now, set from the settings
    static var current = CallNames()

    var own = defaultOwn
    var claude = defaultClaude

    init(own: String = defaultOwn, claude: String = defaultClaude) {
        let own = Self.tidy(own), claude = Self.tidy(claude)
        self.own = own.isEmpty ? Self.defaultOwn : own
        self.claude = claude.isEmpty ? Self.defaultClaude : claude
    }

    static func tidy(_ name: String) -> String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    static func compact(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }

    // MARK: - May it be a name?

    enum Problem: Equatable { case length, taken, command }

    /// Words the app or Siri acts on: as a name they would swallow the command
    private static let commands: Set<String> = [
        "시리", "시리야", "종료", "앱종료", "끝", "그만", "절전", "취소", "네", "예", "응", "아니", "아니요", "집", "회사", "집으로", "회사로", "날씨", "일정", "유튜브", "음악",
        "사진", "사진분석", "회의", "회의듣기", "번역", "실시간번역", "안경", "안경으로듣기", "블루투스", "카톡", "문자", "전화", "요금", "대화", "독서", "독서시작", "독서종료", "책", "설명", "멈춰", "잠깐", "잠깐만", "다음", "메타", "헤이메타", "소리", "스피커", "이어폰",
    ]

    /// nil: fine
    static func problem(_ name: String, other: String) -> Problem? {
        let short = compact(name)
        if !(2...longest).contains(short.count) { return .length }
        if short == compact(other) { return .taken }
        return commands.contains(short) ? .command : nil
    }

    // MARK: - This app's name in front of a command

    /// 동구, 수성, 역촌동: a town or district is spoken about, too. Then only "동구야", "동구," or the name alone calls.
    private static let placeEndings: Set<Character> = ["시", "군", "구", "동", "읍", "면", "리", "역", "도"]
    static func isPlaceLike(_ name: String) -> Bool { name.last.map(placeEndings.contains) ?? false }

    /// "민자야, 오늘 날씨 어때" → "오늘 날씨 어때", "민자" → "". "민자 고속도로" is a toll road, not a call.
    func withoutOwn(_ text: String) -> String {
        let name = NSRegularExpression.escapedPattern(for: own)
        let space = Self.isPlaceLike(own) ? "\\s*[,.!?~]+\\s*|\\s*$" : "[\\s,.!?~]+(?!고속|도로|사업|투자|유치|철도|터널|역사|구간|발전)|$"
        // Example: "민자야 집으로 가자" matches "민자야 " – https://regex101.com/?regex=%5E%EB%AF%BC%EC%9E%90(%5B%EC%95%BC%EC%95%84%5D%5B%5Cs%2C.!%3F~%5D*%7C%5B%5Cs%2C.!%3F~%5D%2B%7C%24)
        let pattern = "^\\s*(?:(?:헤이|안녕)\\s+)?\(name)(?:\\s?[야아](?![가-힣])[\\s,.!?~]*|\(space))"
        return text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Called during a meeting: only with "야"/"아" or "헤이", because the name alone may be a person who is talked about
    var wakePhrases: [[String]] {
        let words = own.lowercased().split(separator: " ").map(String.init)
        guard let last = words.last else { return [] }
        // The recognition also writes the call apart: "민자 야"
        return ["야", "아"].map { words.dropLast() + [last + $0] } + [words + ["야"], ["헤이"] + words]
    }

    // MARK: - The Claude app's name

    private static let endings = ["", "야", "아", "이", "를", "을", "랑", "이랑", "하고", "한테", "이한테", "에게", "앱", "앱을"]

    /// The name alone: "동구", "동구야"
    func isClaudeAlone(_ compact: String) -> Bool { ["", "야", "아"].contains { compact == Self.compact(claude) + $0 } }

    /// "동구 불러 줘", "동구랑 대화할래" - not "동구 날씨 어때" or "동구 맛집 이야기해 줘": the name comes first, and what is
    /// wanted follows at once
    func callsClaude(_ compact: String, wanted: [String]) -> Bool {
        let name = Self.compact(claude)
        return Self.endings.contains { ending in wanted.contains { compact.hasPrefix(name + ending + $0) || compact.hasPrefix(name + ending + "좀" + $0) } }
    }

    // MARK: - Said to the user

    /// "“민자”라고", "“은별”이라고"
    var ownQuoted: String { "“\(own)”" + (Self.endsInConsonant(own) ? "이라고" : "라고") }

    static func endsInConsonant(_ word: String) -> Bool {
        let first: UInt32 = 0xAC00, last: UInt32 = 0xD7A3, finals: UInt32 = 28
        guard let value = word.unicodeScalars.last?.value, (first...last).contains(value) else { return false }
        return (value - first) % finals != 0
    }

    /// The person's names, for the instruction to the model
    var note: String {
        "\n- The person calls this app, and so you, \"\(own)\"; they call the Claude app \"\(claude)\" (\"\(claude) 불러 줘\" -> open_claude)."
            + (Self.isPlaceLike(claude) ? " In a question about a place \"\(claude)\" is the place." : "")
    }

    /// Opens the shortcut of this name in the Shortcuts app, where Siri's name for it is changed (documented by Apple)
    static func shortcutPage(_ name: String) -> URL? {
        var parts = URLComponents()
        (parts.scheme, parts.host) = ("shortcuts", "open-shortcut")
        parts.queryItems = [URLQueryItem(name: "name", value: tidy(name))]
        return parts.url
    }
}

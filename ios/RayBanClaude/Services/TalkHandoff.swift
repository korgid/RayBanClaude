import Foundation

/// This app answers by itself; the official Claude app (its own voice) is opened when the user calls it. Everything here is
/// judgement without iPhone or sound, so it is checked before every build (ios/Checks/Handoff).
///
/// The way there is the user's own shortcut: Apple documents running a shortcut by link, and the Claude app offers its
/// voice conversation as a shortcut action. A shortcut can be missing, broken, or open this very app – then the user
/// must not end up in a circle, and the Claude app is opened directly.
struct TalkHandoff {
    /// The user's names (2026-12-26): "시리야, 동구" is the Claude app, "시리야, 민자" is this one
    static let defaultShortcut = "동구"
    /// The names before; still stored on iPhones that had those builds
    private static let formerDefaults: Set<String> = ["클로드시작", "듣기시작"]
    /// Tried when "동구" does not exist: the user may not have renamed the shortcut yet
    private static let formerShortcut = "듣기시작"

    /// The user renamed the shortcut: a stored old default follows, a name of the user's own stays
    static func currentName(stored: String?) -> String {
        guard let stored, !formerDefaults.contains(stored) else { return defaultShortcut }
        return stored
    }

    /// The shortcut to run next, nil: open the Claude app without one.
    /// - wanted: the name in Settings
    /// - tried: already run for this request and reported missing or broken
    static func shortcut(wanted: String, tried: [String], trust: ShortcutTrust) -> String? {
        let names = wanted == defaultShortcut ? [wanted, formerShortcut] : [wanted]
        return names.first { !$0.isEmpty && !tried.contains($0) && trust.usable($0) }
    }

    // MARK: - What the user said

    /// This app's own name in front of a command: "민자야, 오늘 날씨 어때" → "오늘 날씨 어때", "민자" → "".
    /// "민자 고속도로" is a toll road, not a call.
    /// Example: "민자야 집으로 가자" matches "민자야 " – https://regex101.com/?regex=%5E%EB%AF%BC%EC%9E%90(%EC%95%BC)%3F(%5B%5Cs%2C.!%3F~%5D%2B%7C%24)
    private static let ownName = "^\\s*(?:(?:헤이|안녕)\\s+)?민자(?:야(?![가-힣])[\\s,.!?~]*|[\\s,.!?~]+(?!고속|도로|사업|투자|유치|철도|터널|역사|구간|발전)|$)"

    static func withoutOwnName(_ text: String) -> String {
        text.replacingOccurrences(of: ownName, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let claudeWords = ["클로드", "claude"]
    /// The user's name for the Claude app is also a district: only "동구 불러 줘" and "동구랑 대화할래" call it, not
    /// "동구 날씨 어때" or "동구 맛집 이야기해 줘". The name comes first, and what is wanted follows at once.
    private static let claudeName = "동구"
    private static let nameEndings = ["", "야", "를", "랑", "이랑", "하고", "한테", "에게", "앱", "앱을"]

    private static func callsByName(_ compact: String, wanted: [String]) -> Bool {
        nameEndings.contains { ending in wanted.contains { compact.hasPrefix(claudeName + ending + $0) } }
    }

    private static let talkWords = ["대화", "얘기", "이야기", "열어", "불러", "연결", "바꿔", "넘겨", "넘어", "talk", "open", "switch"]
    /// The names of the user's shortcut. "대화하자" without a name is meant for this app.
    private static let bareCommands: Set<String> = ["듣기시작", "동구", "동구야"]
    /// This app itself, a question about something, or a file kept here
    private static let otherMeaning = ["안경", "종료", "끝", "그만", "요약", "기록", "뭐", "무엇", "어떻게", "왜", "?", "검색", "일정", "하지마", "말고", "전화", "문자", "카톡"]
    private static let maxCommandLetters = 18

    /// "클로드랑 대화할래", "클로드 앱 열어 줘", "대화 시작": done at once, without asking the API first
    /// - Parameter answering: this app has just asked something ("어느 구예요?"), so the name alone is the district
    static func asksToTalk(_ text: String, answering: Bool = false) -> Bool {
        let lowered = text.lowercased()
        let compact = String(lowered.filter { $0.isLetter || $0.isNumber || $0 == "?" })
        guard !compact.isEmpty, compact.count <= maxCommandLetters else { return false }
        if bareCommands.contains(compact) { return !answering || compact != claudeName }
        guard !otherMeaning.contains(where: { compact.contains($0) }) else { return false }
        return callsByName(compact, wanted: talkWords)
            || claudeWords.contains { compact.contains($0) } && talkWords.contains { compact.contains($0) }
    }

    /// May the tool `open_claude` be followed? Only when the user's own words name the Claude app.
    static func callsClaude(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        if callsByName(compact, wanted: talkWords + ["물어", "물을", "켜"]) { return true }
        guard let name = claudeWords.first(where: { compact.contains($0) }) else { return false }
        let others = ["앱", "app", "한테", "에게", "공식", "켜"]
        return (talkWords + others).contains { compact.replacingOccurrences(of: name, with: "").contains($0) }
    }

    private static let meetingRequests = ["회의듣기", "회의들어줘", "회의브리핑", "미팅브리핑", "meetingbriefing"]
    private static let meetingOtherMeaning = ["기록", "요약", "일정", "종료", "끝", "그만", "메모"]

    /// "회의듣기 시작" while meeting listening is switched off: the user is told so and taken to the Claude app
    static func asksForMeeting(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters else { return false }
        return meetingRequests.contains { compact.contains($0) } && !meetingOtherMeaning.contains { compact.contains($0) }
    }

    // MARK: - After a function

    /// Does the app itself wait for something: it asked a question, a calendar entry or a card is open, or a photo was
    /// just discussed?
    static func keepsListening(after answer: String, waiting: Bool, photo: Bool) -> Bool {
        if waiting || photo { return true }
        let closing = CharacterSet(charactersIn: "\"'”’)」 ").union(.whitespacesAndNewlines)
        return answer.trimmingCharacters(in: closing).hasSuffix("?")
    }

    enum AfterAnswer: Equatable {
        /// The app waits for an answer; when none comes it says that it is ending
        case listen
        /// Everything is done, but the user may go on; without a word it ends without a word
        case listenQuietly
        case letGo
    }

    /// - Parameter elsewhere: a route or video was opened, and this app cannot listen beside it
    static func next(after answer: String, waiting: Bool, photo: Bool, elsewhere: Bool, mayListen: Bool) -> AfterAnswer {
        if keepsListening(after: answer, waiting: waiting, photo: photo) { return .listen }
        let said = !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return said && mayListen && !elsewhere ? .listenQuietly : .letGo
    }

    /// The voice of KakaoNavi or KakaoMap, heard through the microphone from a car's loudspeaker: not a command
    private static let guidanceWords = ["안내를시작", "안내를종료", "경로를재", "경로를다시", "미터앞", "미터전방", "킬로미터", "전방에", "좌회전", "우회전", "유턴", "직진",
                                        "과속", "단속", "제한속도", "차로로", "목적지까지", "목적지에도착", "목적지부근"]

    static func isRouteVoice(_ text: String) -> Bool {
        let compact = String(text.filter { $0.isLetter || $0.isNumber })
        return guidanceWords.contains { compact.contains($0) }
    }

    // MARK: - Links

    static let failedHost = "claude-talk-failed"

    /// Runs the user's shortcut. No `x-success`: it would bring this app back in front of the conversation.
    static func shortcutURL(name: String) -> URL? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        guard let encoded = encode(name) else { return nil }
        return URL(string: "shortcuts://x-callback-url/run-shortcut?name=\(encoded)&x-error=raybanclaude%3A%2F%2F\(failedHost)")
    }

    private static func encode(_ text: String) -> String? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        // alphanumerics also covers Hangul: only ASCII may stay as it is
        allowed.formIntersection(CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(127)))
        return text.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    /// Anthropic cuts the text off at about 14,000 characters of the link; one Hangul syllable takes nine of them
    static let maxQuestionLetters = 1_400

    /// The Claude app itself, without a shortcut. With a question the new chat has it already written in the message
    /// field; the link never sends it, the user does.
    static func appURL(question: String? = nil) -> URL? { newChat("claude://claude.ai/new", question) }
    /// The same as a web link, for when the app does not answer to its own scheme
    static func appLink(question: String? = nil) -> URL? { newChat("https://claude.ai/new", question) }

    private static func newChat(_ base: String, _ question: String?) -> URL? {
        let words = (question ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, let encoded = encode(String(words.prefix(maxQuestionLetters))) else { return URL(string: base) }
        return URL(string: "\(base)?q=\(encoded)")
    }

    // MARK: - Did the shortcut lead to Claude?

    enum Return: Equatable {
        /// The shortcut reported an error (missing or broken)
        case error
        /// The shortcut started listening in this app: it was made for this app, not for Claude
        case listening
        /// This app was simply in front again
        case front
    }

    /// Back this quickly means the shortcut did not lead to the Claude app
    static let bounceWindow: TimeInterval = 8
    static let errorWindow: TimeInterval = 60

    let startedAt: Date
    /// This app has really left the screen (otherwise "in front again" means nothing)
    var leftScreen = false

    func isBounce(_ way: Return, at now: Date) -> Bool {
        let age = now.timeIntervalSince(startedAt)
        guard age >= 0 else { return false }
        switch way {
        case .error: return age <= Self.errorWindow
        case .listening: return age <= Self.bounceWindow
        case .front: return leftScreen && age <= Self.bounceWindow
        }
    }
}

/// Remembers a shortcut that does not lead to Claude, so the detour is not taken again and again.
/// A quick return can also be the user's own doing: only an error, or two returns in a row, count.
struct ShortcutTrust: Codable, Equatable {
    private(set) var name = ""
    private(set) var bounces = 0
    static let limit = 2

    func usable(_ wanted: String) -> Bool { wanted != name || bounces < Self.limit }

    mutating func bounced(_ used: String, way: TalkHandoff.Return) {
        if used != name { self = ShortcutTrust(name: used) }
        bounces = way == .error ? Self.limit : bounces + 1
    }

    /// It led to Claude, or the user wants to try it again
    mutating func reset() { self = ShortcutTrust() }

    init(name: String = "") { self.name = name }

    private static let key = "RayBanClaudeTalkShortcutTrust"

    static func load() -> ShortcutTrust {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ShortcutTrust.self, from: $0) } ?? ShortcutTrust()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

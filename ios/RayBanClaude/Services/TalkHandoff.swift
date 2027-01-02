import Foundation

/// This app answers by itself; the official Claude app (its own voice) is opened when the user calls it. Everything here is
/// judgement without iPhone or sound, so it is checked before every build (ios/Checks/Handoff).
///
/// The way there is the user's own shortcut: Apple documents running a shortcut by link, and the Claude app offers its
/// voice conversation as a shortcut action. A shortcut can be missing, broken, or open this very app – then the user
/// must not end up in a circle, and the Claude app is opened directly.
struct TalkHandoff {
    /// The names of the shortcut in earlier versions; still stored on iPhones that had those builds
    private static let formerDefaults: Set<String> = ["클로드시작", "듣기시작", "민희"]
    /// Tried when the shortcut does not exist under its name in Settings
    static let formerShortcut = "듣기시작"

    /// Once, with the first version that knows the names: an old default becomes the new one, a name of the user's own stays
    static func currentName(stored: String?) -> String {
        guard let stored, !formerDefaults.contains(stored) else { return CallNames.defaultClaude }
        return stored
    }

    /// The shortcut to run next, nil: open the Claude app without one.
    /// - wanted: the name in Settings
    /// - former: the name before, in case the shortcut itself was not renamed yet
    /// - tried: already run for this request and reported missing or broken
    static func shortcut(wanted: String, former: String, tried: [String], trust: ShortcutTrust) -> String? {
        [wanted, former].first { !$0.isEmpty && !tried.contains($0) && trust.usable($0) }
    }

    // MARK: - What the user said

    private static let claudeWords = ["클로드", "claude"]
    private static let talkWords = ["대화", "얘기", "이야기", "열어", "불러", "연결", "바꿔", "넘겨", "넘어", "켜줘", "켜주", "켜봐", "talk", "open", "switch"]
    /// This app itself, a question about something, or a file kept here
    private static let otherMeaning = ["안경", "종료", "끝", "그만", "요약", "기록", "뭐", "무엇", "어떻게", "왜", "?", "검색", "일정", "하지마", "말고", "전화", "문자", "카톡"]
    private static let maxCommandLetters = 18

    /// "클로드랑 대화할래", "클로드 앱 열어 줘", "대화 시작": done at once, without asking the API first
    /// - Parameter answering: this app has just asked something ("어느 구예요?"), so the name alone is the district
    static func asksToTalk(_ text: String, answering: Bool = false, names: CallNames = .current) -> Bool {
        let lowered = text.lowercased()
        let compact = String(lowered.filter { $0.isLetter || $0.isNumber || $0 == "?" })
        guard !compact.isEmpty, compact.count <= maxCommandLetters else { return false }
        if compact == formerShortcut { return true }
        if names.isClaudeAlone(compact) { return !answering || compact != CallNames.compact(names.claude) }
        guard !otherMeaning.contains(where: { compact.contains($0) }) else { return false }
        // "동구한테 물어봐 줘": without a question of the app before it, too
        return names.callsClaude(compact, wanted: talkWords + ["물어봐"])
            || claudeWords.contains { compact.contains($0) } && talkWords.contains { compact.contains($0) }
    }

    /// "동구 불러 줘" is complete: nothing is won by waiting for the usual pause (2.5 s)
    static let afterCall: TimeInterval = 0.6
    /// "동구" alone may still become "동구 날씨"
    static let afterName: TimeInterval = 1
    private static let callEndings = ["줘", "주세요", "줘요", "줄래", "할래", "할래요", "할게", "할게요", "하자", "열어", "불러", "바꿔", "넘겨"]

    /// How long to wait after the last word when it calls the Claude app; nil: the usual pause
    static func pause(after text: String, names: CallNames = .current) -> TimeInterval? {
        guard asksToTalk(text, names: names) else { return nil }
        let compact = CallNames.compact(text)
        if names.isClaudeAlone(compact) || compact == formerShortcut { return afterName }
        return callEndings.contains(where: compact.hasSuffix) ? afterCall : nil
    }

    /// May the tool `open_claude` be followed? Only when the user's own words name the Claude app.
    static func callsClaude(_ text: String, names: CallNames = .current) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        if names.callsClaude(compact, wanted: talkWords + ["물어", "물을", "켜"]) { return true }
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

    /// The user was over there for longer than any shortcut takes to come back
    func ledToClaude(at now: Date) -> Bool { leftScreen && now.timeIntervalSince(startedAt) > Self.bounceWindow }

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
    /// This shortcut has led to the Claude app before: whoever is back here quickly has come back on purpose
    private(set) var proven = ""

    func usable(_ wanted: String) -> Bool { wanted != name || bounces < Self.limit }

    mutating func bounced(_ used: String, way: TalkHandoff.Return) {
        if way != .error, used == proven { return }
        if used != name || way == .error { self = ShortcutTrust(name: used) }
        bounces = way == .error ? Self.limit : bounces + 1
    }

    /// The user wants to try it again
    mutating func reset() { self = ShortcutTrust() }

    /// It led to Claude: earlier returns no longer count
    mutating func ledToClaude(_ used: String) {
        self = ShortcutTrust(name: used)
        proven = used
    }

    init(name: String = "") { self.name = name }

    private static let key = "RayBanClaudeTalkShortcutTrust"

    static func load() -> ShortcutTrust {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(ShortcutTrust.self, from: $0) } ?? ShortcutTrust()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

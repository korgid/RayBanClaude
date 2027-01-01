import Foundation

// A question that comes as text through the action "질문하기": from Siri, or from a message the user dictated to the glasses
// ("헤이 메타, 민자에게 문자 보내 줘 …") and a message automation hands over. Meta's dictation mishears Korean, so what was
// meant is worked out here where a wrong guess does no harm. Judgement only: checked before every build (ios/Checks/Message).

enum HeardMessage: Equatable {
    /// Goes on as it is: a question or a command that the app knows
    case text(String)
    /// Sounds like a command, but not surely: the app asks "“독서시작”이라고 하신 거예요?"
    case confirm(String)
    /// "아니" to that question
    case declined

    // MARK: The name in front

    private static let calls: Set<String> = ["야", "아"]
    /// One wrong letter is allowed in a name of at least so many (민자 = ㅁㅣㄴㅈㅏ)
    private static let lettersForSlip = 4

    /// Takes "민자야" off the beginning, also written as "민자 야", "미자야" or "인자야". A misheard name counts only with
    /// "야"/"아" and only when something follows: "미자 씨 전화번호" is about a person.
    static func withoutCall(_ text: String, names: CallNames) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        let length = max(names.own.split(separator: " ").count, 1)
        let split = words.count > length && calls.contains(OwnVoice.compact(words[length]))
        let call = OwnVoice.compact(words.prefix(split ? length + 1 : length).joined())
        let rest = words.dropFirst(split ? length + 1 : length).joined(separator: " ")
        let name = OwnVoice.letters(names.own)
        if let last = call.last, calls.contains(String(last)), !rest.isEmpty,
           distance(OwnVoice.letters(String(call.dropLast())), name) <= (name.count >= lettersForSlip ? 1 : 0) {
            return rest
        }
        let bare = names.withoutOwn(text)
        return bare.isEmpty ? text : bare
    }

    // MARK: "독서시작", misheard

    private static let start = "독서시작", stop = "독서종료"
    private static let commands = [(start, start), (start, "독서시작해"), (start, "독서시작해줘"), (stop, stop), (stop, "독서종료해"), (stop, "독서종료해줘")]
    /// Words of their own, one or two letters away from a command
    private static let otherWords: Set<String> = ["독서종류", "독서시간", "독서시합", "독서신작", "도서신작", "도서종류"]
    /// Longer than the longest command: a sentence of its own ("독서실 위치 알려 줘")
    private static let longest = 8
    private static let sureSlips = 1, possibleSlips = 2

    /// nil: nothing like it. `sure` = done without asking
    static func readingCommand(in text: String) -> (command: String, sure: Bool)? {
        let words = OwnVoice.compact(text)
        guard !text.contains("?"), words.count <= longest, !ReadingPlanner.asksToStart(text), !ReadingPlanner.asksToStop(text) else { return nil }
        let heard = OwnVoice.letters(words)
        let near = commands.map { (command: $0.0, slips: distance(heard, OwnVoice.letters($0.1))) }.min { $0.slips < $1.slips }
        guard let near, near.slips <= possibleSlips else { return nil }
        return (near.command, near.slips <= sureSlips && !otherWords.contains(words))
    }

    // MARK: Together

    /// - Parameter asked: what the app asked back a moment ago, if it did
    static func of(_ text: String, names: CallNames, asked: AskedBack?) -> HeardMessage {
        let bare = withoutCall(text, names: names)
        if let command = asked?.command {
            // Before the answer: "독서 시자" said again is the command itself
            if saysYes(bare) { return .text(command) }
            if ReadingPlanner.reply(bare) == .no, !ReadingPlanner.asksToStop(bare) { return .declined }
        }
        guard let guess = readingCommand(in: bare) else { return .text(bare) }
        return guess.sure ? .text(guess.command) : .confirm(guess.command)
    }

    /// (example: 응맞아요, https://regex101.com)
    private static func saysYes(_ text: String) -> Bool {
        ReadingPlanner.reply(text) == .yes
            || OwnVoice.compact(text).range(of: "^(네|예|응|어|그래)?(맞아|맞어|맞습니다|그거야)(요)?$", options: .regularExpression) != nil
    }

    /// How many letters have to be changed, added or left out
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        a.enumerated().reduce(Array(0...b.count)) { row, next in
            b.enumerated().reduce(into: [next.offset + 1]) { new, other in
                let change = row[other.offset] + (next.element == other.element ? 0 : 1)
                new.append(min(change, row[other.offset + 1] + 1, new[other.offset] + 1))
            }
        }.last ?? 0
    }
}

/// What the app asked back, so that "응" in the next message means something. Kept on the iPhone, because iOS may close the
/// app between two messages; only a question of the app is kept, and only for two minutes.
struct AskedBack: Codable, Equatable {
    /// What the person had said, and what the app asked
    let heard: String
    let question: String
    /// Done after a yes; nil = the model asked, and it gets the answer
    var command: String?
    let at: Date

    /// Answering means: hear the question, "헤이 메타, 민자에게 문자 보내 줘 …", and the automation's own wait
    static let lifetime: TimeInterval = 2 * 60
    private static let key = "RayBanClaudeAskedBack"

    /// - Returns: nil when the answer is no question
    static func from(heard: String, answer: String, at now: Date) -> AskedBack? {
        answer.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") ? AskedBack(heard: heard, question: answer, command: nil, at: now) : nil
    }

    func save(in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    static func clear(in defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }

    /// An old one is deleted
    static func fresh(in defaults: UserDefaults = .standard, now: Date = Date()) -> AskedBack? {
        guard let data = defaults.data(forKey: key) else { return nil }
        if let asked = try? JSONDecoder().decode(AskedBack.self, from: data), (0..<lifetime).contains(now.timeIntervalSince(asked.at)) { return asked }
        clear(in: defaults)
        return nil
    }

    /// For the model: the new message together with what it belongs to
    func context(for reply: String) -> String {
        """
        (A moment ago the person said: "\(heard)" and you asked back: "\(question)" The next message is probably the reply to that; \
        if it is clearly a new question, answer only that one. Do not ask back again.)
        \(reply)
        """
    }
}

/// One message can start the automation twice (sent and received are the same number). The same words within a few
/// seconds are answered once.
struct MessageRepeats {
    static let window: TimeInterval = 10
    private var last: (words: String, at: Date)?

    mutating func forget() { last = nil }

    /// Counted from the first one: the user who says it again after the answer is heard
    mutating func isRepeat(_ text: String, at now: Date = Date()) -> Bool {
        let words = OwnVoice.compact(text)
        if let last, last.words == words, (0..<Self.window).contains(now.timeIntervalSince(last.at)) { return true }
        last = (words, now)
        return false
    }
}

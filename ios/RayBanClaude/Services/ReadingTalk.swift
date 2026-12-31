import Foundation

/// While a book is read or explained the iPhone's microphone hears on, and what the user says is done (user, 2026-12-31).
/// What is not clearly meant for the app is left out: it would cost money, and the reading would stop for nothing.
/// Decisions only, without microphone or voice: checked before every build (ios/Checks/Talk).
struct ReadingTalk {
    enum Wish: Equatable {
        /// Called by name, or "잠깐": the reading stops and the app listens
        case listen
        /// "더 천천히 읽어 줘": done at once, then the reading goes on
        case command(String)
        /// Answered first, then the app asks whether to go on
        case question(String)
    }

    /// A question that was cut in two by a breath is put together again
    private var pending: (text: String, at: Date)?
    private static let breath: TimeInterval = 5
    private static let shortest = 4
    /// Nobody asks an app this much in one breath; it is a conversation or the television
    private static let longest = 80

    /// - Parameters:
    ///   - own: the last things the app said itself, as written and as spoken
    ///   - outLoud: through a loudspeaker. The microphone hears the book then, too, and only the name or "잠깐" counts
    ///   - close: the book or an explanation was heard a moment ago; otherwise a question may be meant for someone in the room
    ///   - isCommand: one of the reading's own commands
    ///   - asks: what counts as a question without the name
    mutating func heard(_ text: String, at now: Date, own: [String], outLoud: Bool, close: Bool, names: CallNames, isCommand: (String) -> Bool,
                        asks: (String) -> Bool = ReadingTalk.wantsAnswer) -> Wish? {
        var voice = OwnVoice()
        voice.say(own)
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !voice.says(text) else { return nil }
        let rest = names.withoutOwn(text)
        if rest != text {
            pending = nil
            if rest.isEmpty || OwnVoice.stopWords.contains(OwnVoice.compact(rest)) { return .listen }
            return isCommand(rest) ? .command(rest) : .question(rest)
        }
        if OwnVoice.stopWords.contains(OwnVoice.compact(text)) {
            pending = nil
            return .listen
        }
        guard !outLoud else { return nil }
        if isCommand(text) {
            pending = nil
            return .command(text)
        }
        guard close else { return nil }
        let whole = pending.flatMap { now.timeIntervalSince($0.at) <= Self.breath ? $0.text + " " + text : nil } ?? text
        guard (Self.shortest...Self.longest).contains(OwnVoice.compact(whole).count), asks(whole) else {
            pending = (text, now)
            return nil
        }
        pending = nil
        return .question(whole)
    }

    /// "이 문장 무슨 뜻이야", "군주가 왜 미움을 받아", "쉽게 설명해 줘"
    /// (examples: 이문장무슨뜻이야 and 쉽게설명해줘, https://regex101.com)
    static func wantsAnswer(_ text: String) -> Bool {
        let words = OwnVoice.compact(text)
        func matches(_ pattern: String) -> Bool { words.range(of: pattern, options: .regularExpression) != nil }
        if matches("(줘|줘요|주세요|줄래|줄래요|주실래요|해봐|해봐요)$") { return true }
        return matches("(뭐|뭔|무슨|무엇|왜|누구|누가|어디|언제|어떻게|어떤|어느|얼마|몇|뜻|의미|차이)")
            && matches("(야|지|죠|니|냐|까|가|요|어|아|나|데|은|는|래|해|뜻|의미|왜|뭐|누구|어디|언제)$")
    }
}

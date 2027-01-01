import Foundation

/// What the user can see and hear while speaking into a reading (user, 2027-01-01: "듣고 있는지 알 수가 없어")
enum TalkSign: Equatable {
    case hearing
    case thinking(String)
    case again
    /// Heard, and not understood as meant for the app. Silence looked as if nothing had been heard (user, 2027-01-02)
    case missed(String)

    var korean: String {
        switch self {
        case .hearing: return "듣는 중"
        case .thinking(let words): return words.isEmpty ? "생각하는 중" : "생각하는 중 · “\(words)”"
        case .missed(let words): return "들었는데 무슨 말인지 몰랐어요 · “\(words)”"
        case .again: return "잘 못 들었어요 · 다시 말씀해 주세요"
        }
    }
    var isMissed: Bool { if case .missed = self { return true } else { return false } }
    var english: String {
        switch self {
        case .hearing: return "Listening"
        case .thinking(let words): return words.isEmpty ? "Thinking" : "Thinking · “\(words)”"
        case .missed(let words): return "Heard, but not understood · “\(words)”"
        case .again: return "Not understood · please say it again"
        }
    }
}

/// What the microphone is really doing, for the line on top of the screen. "준비됨 · 부르면 들어요" looked as if the app heard
/// whatever was said, with the microphone switched off (user, 2027-01-02: "이상태에서 그냥 말하면 들어? 듣지 않지")
enum Hearing: Equatable {
    case off
    /// It was asked to listen, and no sound arrives yet
    case starting
    /// A command or an answer
    case command
    case meeting, translation
    /// A meeting or a translation runs, but a call or another app has the microphone
    case resting
    /// Beside a book; through a loudspeaker the name has to come first
    case reading(needsName: Bool)
    /// The microphone runs beside a book for the answers only: switched off in Settings, or the recognition is not there
    case answersOnly
    /// It is switched on, and no sound arrives
    case deaf
    /// "AI 클로드"
    case wakeWord

    var isOn: Bool { ![.off, .starting, .resting, .answersOnly, .deaf].contains(self) }
    /// A tap makes it listen
    var canBeTapped: Bool { [.off, .answersOnly, .deaf].contains(self) }

    func korean(name: String) -> String {
        switch self {
        case .off: return "지금은 안 들어요 · 눌러서 말하기"
        case .starting: return "마이크 켜는 중"
        case .command: return "듣고 있어요 · 말씀하세요"
        case .meeting: return "회의를 듣고 있어요"
        case .translation: return "번역할 말을 듣고 있어요"
        case .resting: return "지금은 안 들어요 · 잠시 쉬는 중"
        case .reading(needsName: true): return "듣고 있어요 · “\(name)”부터 말해요"
        case .reading: return "듣고 있어요 · 그냥 말씀하세요"
        case .answersOnly: return "물어볼 때만 들어요 · 눌러서 말하기"
        case .deaf: return "소리가 안 들어와요 · 눌러서 말하기"
        case .wakeWord: return "“AI 클로드”라고 부르세요"
        }
    }
    func english(name: String) -> String {
        switch self {
        case .off: return "Not listening · tap to speak"
        case .starting: return "Starting the microphone"
        case .command: return "Listening · go ahead"
        case .meeting: return "Listening to the meeting"
        case .translation: return "Listening for the translation"
        case .resting: return "Not listening · paused"
        case .reading(needsName: true): return "Listening · say “\(name)” first"
        case .reading: return "Listening · just speak"
        case .answersOnly: return "Hears answers only · tap to speak"
        case .deaf: return "No sound arrives · tap to speak"
        case .wakeWord: return "Say \"Hey Claude\""
        }
    }
}

/// Somebody has begun to speak and the book has stopped: what happens next, until words show whether it was for the app
struct TalkHold {
    enum Step: Equatable { case wait, goOn, take(String), askAgain }

    private let began: Date
    private var ended: Date?
    private var seconds: Double = 0
    private var words: (text: String?, at: Date)?

    /// The words come about a second after the voice
    private static let writing: TimeInterval = 1.8
    /// A breath between two halves of a question
    private static let breath: TimeInterval = 1.4
    private static let longest: TimeInterval = 12
    /// Shorter than this it was a cough or a word to oneself: not worth a question
    private static let worthAsking = 1.2

    init(at now: Date) { began = now }

    mutating func speaks() { ended = nil }
    mutating func quiet(after seconds: Double, at now: Date) {
        self.seconds += seconds
        ended = now
    }
    /// - Parameter waiting: nil when it was clearly not for the app
    mutating func heard(_ waiting: String?, at now: Date) { words = (waiting, now) }

    func step(at now: Date, mayAsk: Bool) -> Step {
        if now.timeIntervalSince(began) >= Self.longest { return .goOn }
        guard let ended else { return .wait }
        guard let words else {
            guard now.timeIntervalSince(ended) >= Self.writing else { return .wait }
            return mayAsk && seconds >= Self.worthAsking ? .askAgain : .goOn
        }
        guard let text = words.text else { return .goOn }
        guard now.timeIntervalSince(max(ended, words.at)) >= Self.breath else { return .wait }
        return ReadingTalk.seemsAsked(text) ? .take(text) : .goOn
    }
}

/// Whether words need the name, and whether a question counts, at this moment of a reading. One place for every stage and every
/// device, so that all of them can be checked together (ios/Checks/Talk)
struct ReadingEar {
    enum Stage: CaseIterable {
        /// The book or an explanation is being heard
        case speaking
        /// The next sentence or the explanation is on its way; nothing is heard for a moment
        case working
        /// The page is over, and the app waits for the camera button or for a word
        case waiting
        case stopped
        /// The user reads; the app says something only when asked
        case ownReading
    }

    let stage: Stage
    let isOnEars: Bool
    /// Seconds since the app itself was last heard
    let quietFor: TimeInterval

    /// The longest piece of sound that is written down at once, and the writing
    private static let echoLasts: TimeInterval = 9
    private static let afterBook: TimeInterval = 40
    /// Whoever speaks to an app that waits means the app, for some minutes at least
    private static let whileWaiting: TimeInterval = 300

    /// Out of a loudspeaker the microphone hears the app, too. While it is silent there is nothing to mistake, and no name is needed
    var needsName: Bool { !isOnEars && (stage == .speaking || quietFor < Self.echoLasts) }
    /// A question without the name is meant for the app
    var takesQuestions: Bool {
        switch stage {
        case .speaking, .ownReading: return true
        case .working: return quietFor < Self.afterBook
        case .waiting, .stopped: return quietFor < Self.whileWaiting
        }
    }
}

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
    /// What was heard last, was not the app's own voice and led to nothing
    private(set) var missed: String?
    private(set) var wasEcho = false
    private static let worthShowing = 3...30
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
        (missed, wasEcho) = (nil, false)
        // "필요할 때 “설명해 줘”라고 말해 주세요" was said by the app: the command alone is the user's answer to it, never an echo
        guard !voice.says(text) || !outLoud && isCommand(text) else {
            wasEcho = true
            return nil
        }
        let found = wish(in: text, at: now, outLoud: outLoud, close: close, names: names, isCommand: isCommand, asks: asks)
        if found == nil, Self.worthShowing.contains(OwnVoice.compact(text).count) { missed = text }
        return found
    }

    private mutating func wish(in text: String, at now: Date, outLoud: Bool, close: Bool, names: CallNames, isCommand: (String) -> Bool, asks: (String) -> Bool) -> Wish? {
        let rest = names.withoutOwn(text)
        // Also through a loudspeaker, without the name: nobody wants to say it twice
        if ReadingWish.asksToHold(rest) || ReadingWish.asksToStopHearing(rest) || ReadingPlanner.asksToStop(rest) {
            pending = nil
            return .command(rest)
        }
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
        guard (Self.shortest...Self.longest).contains(OwnVoice.compact(whole).count), asks(whole) || ReadingWish.seems(whole) else {
            pending = (text, now)
            return nil
        }
        pending = nil
        return .question(whole)
    }

    /// Words that were heard and are no whole question: the rest may still come
    func waiting(at now: Date) -> String? { pending.flatMap { now.timeIntervalSince($0.at) <= Self.breath ? $0.text : nil } }
    mutating func forget() { pending = nil }

    /// Said into the reading, nothing more came, and it has a word of asking in it: the end was only misheard
    /// (examples: 은혜가무슨뜻인 and 이부분이해, https://regex101.com)
    static func seemsAsked(_ text: String) -> Bool {
        let words = OwnVoice.compact(text)
        return (shortest...longest).contains(words.count) && words.range(of: "(무슨|무엇|뭐|뭔|왜|뜻|의미|이해|설명|알려|어떻게|누구)", options: .regularExpression) != nil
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

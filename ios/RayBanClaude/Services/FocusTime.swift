import Foundation

// "집중 시작": one thing, one goal, and quiet. Longer stretches grow out of what worked the last times (user, 2027-01-02:
// "집중력의 시간을 증대시킬 수 있는 기능"). Why it is built like this, with the sources: STAND.md, "Focus and thinking".
// Decisions and words only, without voice, clock or notification: checked before every build (ios/Checks/FocusThink).

/// One stretch of concentrated work. Kept on the iPhone, so that it goes on when iOS closes the app meanwhile
struct FocusSession: Codable, Equatable {
    var id = UUID()
    /// "책 열 쪽 읽기"; empty = none was named
    var goal: String
    var minutes: Int
    var startedAt: Date
    var pausedAt: Date?
    /// Seconds of all pauses that are over
    var paused: TimeInterval = 0
    /// What comes first after the pause, in the user's own words
    var resumeNote: String?
    /// Thoughts that came in between: put down here, looked at afterwards
    var parked: [String] = []
    /// Over, but how it went was not said yet
    var endedAt: Date?

    enum Phase: Equatable {
        case running(left: TimeInterval), paused, over, ended
    }

    /// Time at the work itself
    func worked(at now: Date) -> TimeInterval {
        max(0, (endedAt ?? pausedAt ?? now).timeIntervalSince(startedAt) - paused)
    }

    func phase(at now: Date) -> Phase {
        if endedAt != nil { return .ended }
        if pausedAt != nil { return .paused }
        let left = Double(minutes) * 60 - worked(at: now)
        return left > 0 ? .running(left: left) : .over
    }

    /// When the time is up, for the notification; nil while it stands still
    func due(from now: Date) -> Date? {
        guard case .running(let left) = phase(at: now) else { return nil }
        return now.addingTimeInterval(left)
    }

    mutating func pause(at now: Date) {
        guard case .running = phase(at: now) else { return }
        pausedAt = now
    }

    mutating func goOn(at now: Date) {
        guard let since = pausedAt else { return }
        paused += now.timeIntervalSince(since)
        pausedAt = nil
    }

    mutating func end(at now: Date) {
        guard endedAt == nil else { return }
        // A pause that nobody ended is no work
        endedAt = pausedAt ?? now
        pausedAt = nil
    }

    /// Whoever forgets to end it did not work until the evening: after half an hour only the chosen time counts
    var minutesWorked: Int {
        let all = worked(at: endedAt ?? startedAt)
        return Int((all > Double(minutes) * 60 + Self.forgotten ? Double(minutes) * 60 : all) / 60)
    }
    private static let forgotten: TimeInterval = 30 * 60
}

/// How often the mind wandered, as the user says
enum FocusDrift: String, Codable, CaseIterable {
    case none, few, often

    var korean: String {
        switch self {
        case .none: return "거의 없었어요"
        case .few: return "가끔 났어요"
        case .often: return "자주 났어요"
        }
    }
    var english: String {
        switch self {
        case .none: return "Hardly"
        case .few: return "Now and then"
        case .often: return "Often"
        }
    }

    /// (examples: 거의없었어, 가끔, 집중이잘안됐어, https://regex101.com)
    static func of(_ text: String) -> FocusDrift? {
        let words = FocusWish.compact(text)
        func has(_ pattern: String) -> Bool { words.range(of: pattern, options: .regularExpression) != nil }
        guard words.count <= 25 else { return nil }
        if has("자주|많이|많았|계속났|계속딴|너무|엄청|잘안됐|잘안되|안됐어|못했|힘들었") { return .often }
        if has("가끔|조금|몇번|한두번|한번|두번|세번|잠깐|약간|중간중간|그럭저럭|보통") { return .few }
        return has("없었|없어|거의|안났|안들었|안했|잘됐|잘했|집중했|집중잘|좋았|전혀") ? FocusDrift.none : nil
    }
}

/// What came of every stretch. On the iPhone only; no days in a row, no comparison with anybody else
struct FocusLog: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var at: Date
        var goal: String
        var planned: Int
        var minutes: Int
        var drift: FocusDrift?
    }

    private(set) var entries: [Entry] = []
    private static let most = 1000

    static let first = 15
    static let shortest = 5
    static let longest = 60
    private static let step = 5

    mutating func add(_ session: FocusSession, drift: FocusDrift?) {
        guard session.minutesWorked >= 1 else { return }
        entries = Array((entries + [Entry(at: session.startedAt, goal: session.goal, planned: session.minutes, minutes: session.minutesWorked, drift: drift)]).suffix(Self.most))
    }

    /// Twice in a row the whole time without much wandering: five minutes more. Twice cut short or restless: five less
    var next: Int {
        guard let last = entries.last else { return Self.first }
        let here = entries.suffix(2).filter { $0.planned == last.planned }
        guard here.count == 2 else { return last.planned }
        if here.allSatisfy(\.held) { return max(last.planned, min(Self.longest, last.planned + Self.step)) }
        return here.allSatisfy(\.fell) ? min(last.planned, max(Self.shortest, last.planned - Self.step)) : last.planned
    }

    /// Said at the end: what it was, and what follows from it for the next time. The person is not praised
    func told(_ entry: Entry, parked: [String]) -> String {
        var lines = [entry.minutes >= entry.planned ? "\(entry.minutes)분을 채우셨어요." : "\(entry.minutes)분 동안 하셨어요."]
        if next > entry.planned { lines.append("두 번 이어서 잘 머무셨으니 다음에는 \(next)분으로 잡아 둘게요.") }
        if next < entry.planned { lines.append("다음에는 \(next)분으로 짧게 잡아 둘게요. 짧아도 온전히 머문 시간이 힘이 돼요.") }
        if !parked.isEmpty { lines.append("맡겨 두신 생각도 있어요. \(parked.joined(separator: ", ")), 이렇게 \(parked.count)개예요.") }
        return lines.joined(separator: " ")
    }

    /// For "나 얼마나 늘었어?"; nil = nothing yet
    func told(at now: Date) -> String? {
        guard !entries.isEmpty else { return nil }
        let week = entries.filter { now.timeIntervalSince($0.at) < 7 * 24 * 3600 }
        var lines = [week.isEmpty ? "집중 시간은 지난 7일 동안 없었어요." : "지난 7일 동안 \(week.count)번, 모두 \(week.reduce(0) { $0 + $1.minutes })분 집중하셨어요."]
        if entries.count >= 2 * Self.side {
            func mean(_ part: ArraySlice<Entry>) -> Int { part.reduce(0) { $0 + $1.minutes } / part.count }
            lines.append("한 번에 머문 시간은 처음 \(Self.side)번이 평균 \(mean(entries.prefix(Self.side)))분, 최근 \(Self.side)번이 평균 \(mean(entries.suffix(Self.side)))분이에요.")
        }
        return lines.joined(separator: " ")
    }
    /// Fewer say nothing
    private static let side = 5
}

private extension FocusLog.Entry {
    var held: Bool { minutes >= planned && drift.map { $0 != .often } == true }
    var fell: Bool { drift == .often || minutes * 5 < planned * 4 }
}

/// What is said about it. The whole sentence has to be the command: "왜 집중이 안 될까" is a question
enum FocusWish: Equatable {
    /// nil minutes: as the last times suggest; nil goal: it is asked for
    case start(minutes: Int?, goal: String?)
    case end, pause, goOn, status
    case park(String)

    static func compact(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }

    private static let time = "(?:\\d{1,3}분|\\d시간(?:\\d{1,2}분|반)?|한시간(?:반|\\d{1,2}분)?|두시간|반시간|오분|십분|십오분|이십분|이십오분|삼십분|사십분|사십오분|오십분|육십분)"
    private static let word = "집중(?:시간|모드|타이머)?"
    private static let begins = "(?:시작|시작해|시작해줘|시작하자|시작할게|시작할래|할게|할래|하자|해볼게|해볼래|해볼까|하고싶어|켜|켜줘|재줘|들어갈게|들어가자)"

    static func of(_ text: String, runs: Bool) -> FocusWish? {
        let words = compact(text)
        func has(_ pattern: String) -> Bool { words.range(of: pattern, options: .regularExpression) != nil }
        // (examples: 집중끝, 집중시간종료해줘, 집중그만할래, https://regex101.com)
        if has("^(민자야)?(이제|그만)?\(word)(은|는|을|를|이)?(이제)?(여기까지|끝|끝내|끝내줘|끝내자|끝낼게|끝낼래|끝났어|종료|종료해|종료해줘|종료할게|그만|그만해|그만할게|그만할래|그만하자|마칠게|마칠래|마쳐줘|꺼|꺼줘|취소|취소해줘)(요)?$") { return .end }
        // (examples: 집중잠깐멈춰, 잠깐집중멈춰줘, 집중조금쉴게, https://regex101.com)
        if has("^(민자야)?(잠깐|잠시|좀)*\(word)(을|를|은)?(잠깐|잠깐만|잠시|조금|조금만|좀)*(멈춰|멈춰줘|멈출게|멈춤|정지|일시정지|쉴게|쉴래|쉬자|쉬었다할게|쉬었다하자)(요)?$") { return .pause }
        // (examples: 집중얼마나남았어, 집중몇분했어, https://regex101.com)
        if has("^(민자야)?(지금)?\(word)(은|는|이|을)?(지금)?(얼마나|몇분|얼마)(째|이나|동안)?(남았어|남았지|됐어|지났어|했어|하고있어)(요)?$") || runs && has("^(민자야)?(이제|지금)?(몇분|얼마나)(남았어|남았지|지났어)(요)?$") { return .status }
        if runs {
            // (examples: 집중다시시작, 다시집중할게, 집중이어서하자, https://regex101.com)
            if has("^(민자야)?(이제)?(다시|이어서|계속)?\(word)(을|를)?(다시|이어서|계속)?\(begins)(요)?$") && has("다시|이어서|계속") { return .goOn }
            if let thought = parked(text) { return .park(thought) }
        }
        // (examples: 집중시작, 25분집중할게, 집중30분시작해줘, https://regex101.com)
        if has("^(민자야)?(이제|그럼|자|나|오늘|지금|우리|부터|다시)*(\(time))?(만|동안|간|짜리)?\(word)(을|를|좀|으로|로)?(다시)?(\(time))?(만|동안|간|짜리)?(으로|로)?(좀)?\(begins)?(요)?$") {
            return .start(minutes: minutes(in: words), goal: nil)
        }
        // "책 읽는 데 30분 집중할게" (example: https://regex101.com)
        let pattern = "^(?:민자야[, ]*)?(?:나 |이제 |지금 |오늘 )?(.{2,40}?)(?:을|를|에|로|으로|는 데|는데|하면서)? ?(?:\(time.replacingOccurrences(of: "분", with: " ?분")) ?)(?:만 |동안 |간 )?집중 ?(?:시작|시작해 ?줘|시작할게|할게|할래|하자|해 ?볼게)요?[.!]?$"
        if let found = groups(pattern, in: text), let goal = found.first, !goal.contains("왜"), !goal.contains("어떻게") {
            // "책 읽는 데" → "책 읽기"
            let isVerb = text.range(of: "\(NSRegularExpression.escapedPattern(for: goal))는 ?데", options: .regularExpression) != nil
            return .start(minutes: minutes(in: words), goal: goal.trimmingCharacters(in: .whitespaces) + (isVerb ? "기" : ""))
        }
        return nil
    }

    /// "우유 사기 나중에 할게", "생각 맡길게, 메일 답장" (example: https://regex101.com)
    private static func parked(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        let patterns = ["^(?:민자야[, ]*)?(?:이거|이 생각|딴생각|생각)?(?:을|를|도|좀)? ?(?:맡길게|맡아 ?줘)요?[,.: ]+(.{2,})$",
                        "^(?:민자야[, ]*)?(.{2,}?)(?:은|는|을|를|라고)? ?(?:나중에|이따가|이따) ?(?:생각할게|생각하자|볼게|할게|하자|해야지)요?$",
                        "^(?:민자야[, ]*)?(.{2,}?)(?:은|는|을|를|라고)? ?(?:맡아|맡길|적어|기억해) ?(?:줘|둬|둘게|놔|놔 ?줘|둘래|게)요?$"]
        return patterns.lazy.compactMap { groups($0, in: text)?.first }.first.flatMap { compact($0).count >= 2 && !says($0, nothingNamed) ? $0 : nil }
    }

    /// "이것 좀 기억해 줘", "조금 이따 하자": no thought is named
    private static let nothingNamed = "^(?:이것?|이거|그것?|그거|저거|조금|좀|잠깐|지금)+$"
    private static func says(_ text: String, _ pattern: String) -> Bool {
        compact(text).range(of: pattern, options: .regularExpression) != nil
    }

    private static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).compactMap { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
    }

    private static let spoken: [(String, Int)] = [("이십오분", 25), ("사십오분", 45), ("십오분", 15), ("이십분", 20), ("삼십분", 30), ("사십분", 40), ("오십분", 50), ("육십분", 60), ("십분", 10), ("오분", 5), ("반시간", 30)]
    static let mostMinutes = 180

    /// Minutes named in the sentence, within reason
    static func minutes(in text: String) -> Int? {
        let words = compact(text)
        func number(_ pattern: String) -> Int? {
            words.range(of: pattern, options: .regularExpression).flatMap { Int(words[$0].prefix { $0.isNumber }) }
        }
        let hours = number("\\d시간").map { $0 * 60 } ?? (words.contains("한시간") ? 60 : words.contains("두시간") ? 120 : nil)
        let total: Int?
        if let hours {
            total = hours + (words.contains("시간반") ? 30 : number("(?<=시간)\\d{1,2}분") ?? 0)
        } else {
            total = number("\\d{1,3}분") ?? spoken.first { words.contains($0.0) }?.1
        }
        return total.map { min(max($0, 1), mostMinutes) }
    }
}

/// The short questions of the app, and what an answer to them means
enum FocusTalk {
    enum Question: Equatable {
        /// What for? It begins in any case
        case goal(minutes: Int)
        case drift, park, note
    }

    static let wait: TimeInterval = 20
    /// Somebody at work has the thought ready
    static let parkWait: TimeInterval = 10

    static func goalQuestion(_ minutes: Int) -> String { "\(minutes)분이에요. 무엇을 어디까지 해 볼까요? 정하지 않고 시작하셔도 돼요." }
    static let driftQuestion = "하시는 동안 딴생각은 얼마나 났어요? 거의 없었는지, 가끔인지, 자주인지 말해 주세요."
    static let noteQuestion = "멈출게요. 돌아와서 무엇부터 하실지 한마디만 남겨 주세요."

    enum Goal: Equatable { case named(String, minutes: Int?), open(minutes: Int?), cancelled }

    /// (examples: 그냥시작, 없어, 취소 and 책 열 쪽 읽기, 20분, https://regex101.com)
    static func goal(_ text: String) -> Goal {
        let words = FocusWish.compact(text)
        let minutes = FocusWish.minutes(in: text)
        if words.range(of: "^(민자야)?(아니|아니야|그냥)*(취소|취소해|취소해줘|안할래|안해|그만|그만할래|그만둘래|나중에할게|나중에|다음에할게)(요)?$", options: .regularExpression) != nil { return .cancelled }
        if words.range(of: "^(민자야)?(아니|아니야|아니요|응|네|어|음|그냥|일단|바로)*(시작|시작해|시작해줘|시작하자|시작할게|없어|없이시작|몰라|모르겠어|안정할래|정하지말고시작|\\d{1,3}분|\\d{1,3}분시작|\\d{1,3}분만|\\d{1,3}분으로)?(요)?$", options: .regularExpression) != nil { return .open(minutes: minutes) }
        // "책 열 쪽 읽기 20분": the time is no part of the goal
        let named = text.replacingOccurrences(of: "[, ]*\\d{1,3} ?분( ?동안|만|으로)?[, ]*$", with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,!"))
        return .named(String((named.isEmpty ? text : named).prefix(longestGoal)), minutes: named == text ? nil : minutes)
    }
    private static let longestGoal = 60

    /// The plan for the moment when the mind wanders is said the first times only
    static func startLine(_ session: FocusSession, grown: Bool, explains: Bool) -> String {
        var line = session.goal.isEmpty ? "\(session.minutes)분 시작할게요." : "“\(session.goal)”, \(session.minutes)분 시작할게요."
        if grown { line += " 지난번보다 5분 길어요." }
        if explains { line += " 딴생각이 나면 화면의 “맡기기”를 누르고 한마디만 남긴 뒤에 하던 데로 돌아오세요. 시간이 되면 소리로 알려 드려요." }
        return line
    }
    static let explainedTimes = 3

    static func resumeLine(_ session: FocusSession, at now: Date) -> String {
        let note = session.resumeNote.map { "“\($0)”부터예요. " } ?? ""
        return note + left(session, at: now)
    }

    static func left(_ session: FocusSession, at now: Date) -> String {
        switch session.phase(at: now) {
        case .running(let left): return "\(max(1, Int((left / 60).rounded(.up))))분 남았어요."
        case .paused: return "멈춰 있어요. “집중 다시 시작”이라고 하시면 이어서 재요."
        case .over, .ended: return "정하신 \(session.minutes)분이 지났어요."
        }
    }
}

extension FocusLog {
    private static let key = "RayBanClaudeFocusLog"
    static var stored: FocusLog {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(FocusLog.self, from: $0) } ?? FocusLog() }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key) }
    }
}

extension FocusSession {
    private static let key = "RayBanClaudeFocusSession"
    static var stored: FocusSession? {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(FocusSession.self, from: $0) } }
        set {
            guard let newValue else { return UserDefaults.standard.removeObject(forKey: key) }
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: key)
        }
    }
}

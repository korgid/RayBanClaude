import Foundation

/// Standby: the glasses' microphone stays open and the app waits for its own name, without Siri and without cost.
/// Judgement only, without microphone: checked before every build (ios/Checks/Standby).
///
/// The recognition hands over everything it heard since it was started, minutes of other people's talk included.
/// "민자야" calls anywhere in it. "민자" alone is also a word that is talked about (민자 고속도로), so it calls only at the
/// beginning of what is said, or when nothing follows it.
struct StandbyCall: Equatable {
    enum Verdict: Equatable {
        case nothing
        /// The bare name was the last word: a call if nothing follows within `settles`
        case perhaps
        /// Called; what was said after the name so far ("" = nothing yet)
        case called(String)
    }

    /// A pause this long separates two utterances
    static let pause: TimeInterval = 0.8
    /// So long nothing may follow the bare name
    static let settles: TimeInterval = 0.8

    private var text = ""
    private var changedAt: Date
    /// What had been heard before the last pause
    private var before = ""

    init(at now: Date = Date()) { changedAt = now }

    mutating func hear(_ heard: String, names: CallNames = .current, at now: Date = Date()) -> Verdict {
        let next = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !next.isEmpty, next != text else { return .nothing }
        if now.timeIntervalSince(changedAt) >= Self.pause { before = text }
        text = next
        changedAt = now
        if let rest = Self.afterCall(in: next, names: names) { return .called(rest) }
        let said = utterance(of: next)
        let words = Self.words(said)
        if words.last.map({ Self.compact($0) == Self.compact(names.own) }) == true { return .perhaps }
        guard let first = words.first, Self.compact(first) == Self.compact(names.own) else { return .nothing }
        let rest = names.withoutOwn(said)
        return rest == said || rest.isEmpty ? .nothing : .called(rest)
    }

    /// The command in what the recognition has heard by now, once the app was called
    func command(in heard: String, names: CallNames = .current) -> String {
        if let rest = Self.afterCall(in: heard, names: names) { return rest }
        let own = Self.compact(names.own)
        let words = Self.words(utterance(of: heard))
        guard let index = words.lastIndex(where: { Self.compact($0) == own }) else { return words.joined(separator: " ") }
        return Self.tidy(words[(index + 1)...])
    }

    private func utterance(of heard: String) -> String {
        guard !before.isEmpty, heard.hasPrefix(before) else { return heard }
        return String(heard.dropFirst(before.count))
    }

    /// "민자야", "민자아", "헤이 민자" anywhere: the words after it, nil without a call
    private static func afterCall(in heard: String, names: CallNames) -> String? {
        let words = words(heard)
        let own = compact(names.own)
        for (index, word) in words.enumerated() {
            let short = compact(word)
            let hey = index > 0 && ["헤이", "해이"].contains(compact(words[index - 1])) && short == own
            if hey || short == own + "야" || short == own + "아" { return tidy(words[(index + 1)...]) }
            // Written together: "민자야집으로"; "민자야말로" is no call
            guard short.hasPrefix(own + "야") else { continue }
            let glued = String(short.dropFirst(own.count + 1))
            if !glued.hasPrefix("말로") { return tidy([glued] + words[(index + 1)...]) }
        }
        return nil
    }

    private static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    private static func tidy<Words: Sequence>(_ words: Words) -> String where Words.Element == String {
        words.joined(separator: " ").trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private static func compact(_ text: String) -> String { CallNames.compact(text) }

    // MARK: - Switched by voice

    /// "대기 켜 줘" / "대기 꺼 줘". The whole sentence has to be the command; nil = something else
    static func wantsStandby(_ said: String) -> Bool? {
        let short = compact(said)
        let names = ["대기", "대기모드", "이름대기", "안경대기"]
        let on = ["켜", "켜줘", "켜줘요", "시작", "시작해", "시작해줘", "해", "해줘"]
        let off = ["꺼", "꺼줘", "꺼줘요", "끄기", "종료", "종료해", "종료해줘", "그만", "그만해", "하지마"]
        if names.contains(where: { name in on.contains { short == name + $0 } }) { return true }
        if names.contains(where: { name in off.contains { short == name + $0 } }) { return false }
        return nil
    }
}

/// Where standby may hold the microphone. Only on the glasses: held on a car it would show a phone call all the time.
enum StandbyPlace: Equatable {
    case glasses
    /// The glasses are not there (folded, out of reach): they may come back
    case nothing
    /// The sound belongs on a car or another device
    case elsewhere

    static func of(available: [ListeningPlanner.Device], place: ListeningPlace) -> StandbyPlace {
        switch ListeningPlanner.target(available: available, current: nil, place: place)?.kind {
        case .glasses?: return .glasses
        case let kind? where kind.isOther: return .elsewhere
        default: return .nothing
        }
    }
}

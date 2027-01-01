import Foundation

/// Tells the app's own voice, picked up by the microphone, from the user's. The recognition mishears the loudspeaker
/// ("군병원에" comes back as "군병원의"), so words are compared by their letters (ㄱㅜㄴ…) and a letter may differ.
/// Whatever is not clearly the user is left out: a question the app asks itself costs money and may go on without end.
/// Checks: ios/Checks/OwnVoice.
struct OwnVoice {
    enum Verdict: Equatable {
        case ignore
        /// "그만", "잠깐": stop and wait for what comes
        case stop
        /// The user's own words: stop, the question starts with them
        case command(String)
    }

    /// One of these alone is enough to stop the answer
    static let stopWords: Set<String> = ["그만", "그만해", "잠깐", "잠깐만", "잠시만", "멈춰", "멈춰봐", "스톱", "됐어", "됐어요",
                                         "stop", "wait", "enough", "quiet"]
    /// A stop word counts among the newest words only; the ones before may be the answer, misheard
    private static let newestWords = 2
    /// Own speech counts from this many new words in a row and letters (a cough or one stray word does not)
    private static let minWords = 2
    private static let minLetters = 5
    private static let minWordLength = 2
    /// One letter in so many may be misheard; shorter words have to be the same
    private static let lettersPerSlip = 6
    /// What still comes out of the loudspeaker when the listening starts is the end of the answer
    private static let endingLetters = 30
    /// The recognition needs a moment: words that begin to arrive within this time may still be the end of the answer
    static let fades: TimeInterval = 2

    private var said: [Character] = []
    private var known: [String: Bool] = [:]

    // MARK: While the app speaks

    /// - Parameter forms: the text as written and as it is read aloud ("ISO 14001", "아이에스오 만 사천일")
    mutating func say(_ forms: [String]) {
        said += forms.flatMap(Self.letters)
        known.removeAll()
    }

    /// What the microphone heard so far while the app speaks
    /// - Parameter outLoud: through a loudspeaker, where the microphone hears the whole answer: then only a stop word
    ///   counts (and the app's name, which the caller looks for first)
    mutating func verdict(on heard: String, outLoud: Bool) -> Verdict {
        let words = heard.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.suffix(Self.newestWords).contains(where: { Self.stopWords.contains(Self.compact($0)) && !isOwn($0) }) { return .stop }
        guard !outLoud else { return .ignore }
        // Misheard words lie scattered between the ones that are known; the user's come one after the other
        var run: [String] = []
        for word in words {
            if Self.compact(word).count >= Self.minWordLength, isOwn(word) {
                if Self.isEnough(run) { break }
                run = []
            } else {
                run.append(word)
            }
        }
        guard Self.isEnough(run), let start = words.indices.first(where: { words[$0...].starts(with: run) }) else { return .ignore }
        return .command(words[start...].joined(separator: " "))
    }

    private static func isEnough(_ run: [String]) -> Bool {
        let counted = run.map(compact).filter { $0.count >= minWordLength }
        return counted.count >= minWords && counted.reduce(0) { $0 + $1.count } >= minLetters
    }

    private mutating func isOwn(_ word: String) -> Bool {
        let key = Self.compact(word)
        if let answer = known[key] { return answer }
        let answer = Self.occurs(Self.letters(key), in: said)
        known[key] = answer
        return answer
    }

    /// Is this part of what the app is saying?
    func says(_ words: String) -> Bool { Self.occurs(Self.letters(words), in: said) }

    // MARK: Right after the app spoke

    /// Takes the end of the answer off the beginning of what was heard: "못했어요 내일 날씨는" → "내일 날씨는".
    /// - Parameter last: the forms of what was said last. After a question nothing is taken off:
    ///   "이 주소가 맞아요?" is answered with "맞아요".
    static func withoutEnding(_ heard: String, last: [String]) -> String {
        guard let text = last.first, !text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") else { return heard }
        let endings = last.map { Array(letters($0).suffix(endingLetters)) }
        let words = heard.split(whereSeparator: \.isWhitespace).map(String.init)
        let echoed = stride(from: words.count, to: 0, by: -1).first { count in
            let start = compact(words.prefix(count).joined())
            return start.count >= minWordLength && !stopWords.contains(start) && endings.contains { occurs(letters(start), in: $0) }
        }
        return words.dropFirst(echoed ?? 0).joined(separator: " ")
    }

    // MARK: Comparing

    static func compact(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }

    /// Is `word` somewhere in `text`, give or take a misheard letter?
    static func occurs(_ word: [Character], in text: [Character]) -> Bool {
        guard !word.isEmpty else { return true }
        let slips = word.count / lettersPerSlip
        // Fewest changes that turn the word's first letters into a stretch of the text ending at the current place
        var row = Array(0...word.count)
        return text.contains { letter in
            var diagonal = row[0]
            for i in 1...word.count {
                let change = diagonal + (word[i - 1] == letter ? 0 : 1)
                diagonal = row[i]
                row[i] = min(change, row[i] + 1, row[i - 1] + 1)
            }
            return row[word.count] <= slips
        }
    }

    private static let leads = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ")
    private static let finals = Array(" ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ")
    private static let firstSyllable = 0xAC00
    private static let syllables = 11_172

    /// How many letters have to be changed, added or left out
    static func distance(_ a: [Character], _ b: [Character]) -> Int {
        a.enumerated().reduce(Array(0...b.count)) { row, next in
            b.enumerated().reduce(into: [next.offset + 1]) { new, other in
                let change = row[other.offset] + (next.element == other.element ? 0 : 1)
                new.append(min(change, row[other.offset + 1] + 1, new[other.offset] + 1))
            }
        }.last ?? 0
    }

    /// "군병" → ㄱㅜㄴㅂㅕㅇ. The same sign at the beginning and the end of a syllable: "것이" and "거시" sound alike
    static func letters(_ text: String) -> [Character] {
        compact(text.precomposedStringWithCanonicalMapping).flatMap { character -> [Character] in
            guard let scalar = character.unicodeScalars.first else { return [] }
            let index = Int(scalar.value) - firstSyllable
            guard (0..<syllables).contains(index) else { return [character] }
            let (rest, final) = (index / finals.count, index % finals.count)
            return [leads[rest / vowels.count], vowels[rest % vowels.count]] + (final == 0 ? [] : [finals[final]])
        }
    }
}

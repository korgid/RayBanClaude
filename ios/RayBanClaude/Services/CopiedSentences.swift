import Foundation

// The sentence the user wants to copy by hand, found on the pages that were read, and what was copied so far (user, 2027-01-02:
// "필사 기능 넣어줘"). Without Claude, so it costs nothing. Decisions only: checked before every build (ios/Checks/Talk).

extension CopySentence {
    /// One page of the book as it is printed
    struct Page: Equatable, Identifiable {
        let id: Int
        var number: Int?
        var sentences: [String]
    }

    struct Found: Equatable {
        let sentence: String
        let page: Int?
        /// 0 = heard letter by letter as it is printed
        let cost: Double
        var isSure: Bool { cost <= sure }
    }
    private static let sure = 0.1

    /// - Parameters:
    ///   - sources: each as `ReadingPlanner.source` gives it, with the pages that are on the picture, the open ones last
    /// (example of the line with a number: "— 144쪽 —", https://regex101.com)
    static func pages(_ sources: [(numbers: [Int], text: String)]) -> [Page] {
        var pages: [Page] = []
        for source in sources {
            var page = Page(id: pages.count, number: source.numbers.count == 1 ? source.numbers.first : nil, sentences: [])
            for line in source.text.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
                if line.range(of: "^— \\d+쪽 —$", options: .regularExpression) != nil {
                    if !page.sentences.isEmpty { pages.append(page) }
                    page = Page(id: pages.count, number: Int(line.filter(\.isNumber)), sentences: [])
                } else if !(line.hasPrefix("[") && line.hasSuffix("]")) { // a heading
                    page.sentences += ReadingPlanner.sentences(line).filter { isWhole($0) }
                }
            }
            if !page.sentences.isEmpty { pages.append(page) }
        }
        return pages
    }

    /// A place that could not be read cannot be copied, and a page number alone is no sentence
    private static func isWhole(_ sentence: String) -> Bool { !sentence.contains("?]") && ReadingPlanner.compact(sentence).count >= shortestSentence }
    private static let shortestSentence = 4

    /// The sentence that was read aloud, or only its beginning: compared by sound, taken as it is printed. The open page comes first
    static func find(_ heard: String, in pages: [Page]) -> Found? {
        let words = withoutWish(heard)
        guard words.count >= fewestHeard else { return nil }
        let said = OwnVoice.letters(words), limit = words.count < few ? strict : loose
        var best: Found?
        for page in pages.reversed() {
            for sentence in page.sentences {
                let cost = cost(said, OwnVoice.letters(sentence))
                if cost <= limit, cost < best?.cost ?? .infinity { best = Found(sentence: sentence, page: page.number, cost: cost) }
            }
            if best?.isSure == true { break }
        }
        return best
    }
    private static let fewestHeard = 4
    private static let few = 8
    private static let strict = 0.15
    private static let loose = 0.3

    /// (examples: …유의해야합니다이문장쓸래 and …미움을부터, https://regex101.com)
    private static func withoutWish(_ heard: String) -> String {
        OwnVoice.compact(CallNames.current.withoutOwn(heard))
            .replacingOccurrences(of: "(이|라는|이라는)?(문장|구절)(으로|을|를|부터)?(쓸래|쓸게|할래|할게|하자|해줘|필사할래|필사할게|필사하자|찾아줘)?(요)?$", with: "", options: .regularExpression)
    }

    enum Answer: Equatable { case sentence(Found), ours, stop, command, question, unknown }
    /// The answer to "어떤 문장을 쓸까요?". A sentence of the book may sound like a question or a command: when it clearly stands there, it is meant
    static func answer(_ words: String, in pages: [Page], isCommand: (String) -> Bool, isQuestion: (String) -> Bool) -> Answer {
        if reply(words) == .stop { return .stop }
        if leavesIt(words) { return .ours }
        let found = find(words, in: pages)
        if let found, found.isSure, ReadingPlanner.compact(words).count >= few { return .sentence(found) }
        if isCommand(words) { return .command }
        if isQuestion(words), found?.isSure != true { return .question }
        return found.map { .sentence($0) } ?? .unknown
    }

    /// The share of letters that differ
    private static func cost(_ said: [Character], _ sentence: [Character]) -> Double {
        // More was said than this sentence: how well it is contained, and how much of the words it explains
        if Double(said.count) > Double(sentence.count) * longer {
            return Double(edits(sentence, in: said, fromStart: false)) / Double(sentence.count) + unexplained * (1 - Double(sentence.count) / Double(said.count))
        }
        let (atStart, anywhere) = (edits(said, in: sentence, fromStart: true), edits(said, in: sentence, fromStart: false))
        return min(Double(atStart) / Double(said.count), Double(anywhere) / Double(said.count) + inTheMiddle)
    }
    private static let longer = 1.1
    private static let unexplained = 0.3
    private static let inTheMiddle = 0.03

    /// Fewest changes that turn `part` into a stretch of `text`
    private static func edits(_ part: [Character], in text: [Character], fromStart: Bool) -> Int {
        var row = Array(0...part.count)
        var fewest = row[part.count]
        for (index, letter) in text.enumerated() {
            var diagonal = row[0]
            row[0] = fromStart ? index + 1 : 0
            for i in 1...part.count {
                let change = diagonal + (part[i - 1] == letter ? 0 : 1)
                diagonal = row[i]
                row[i] = min(change, row[i] + 1, row[i - 1] + 1)
            }
            fewest = min(fewest, row[part.count])
        }
        return fewest
    }
}

/// A sentence the user has copied by hand
struct CopiedSentence: Codable, Equatable, Identifiable {
    var id = UUID()
    let text: String
    var page: Int?
    /// As the user has typed it; the app knows no titles
    var book: String?
    var at: Date

    /// "군주론 · 144쪽"
    var source: String { [book.flatMap { $0.isEmpty ? nil : $0 }, page.map { "\($0)쪽" }].compactMap { $0 }.joined(separator: " · ") }
    var shared: String { source.isEmpty ? text : "\(text)\n(\(source))" }

    /// Copied again: once in the list, on top, and what is known about it stays
    static func adding(_ new: CopiedSentence, to all: [CopiedSentence]) -> [CopiedSentence] {
        var new = new
        if let old = all.first(where: { ReadingPlanner.compact($0.text) == ReadingPlanner.compact(new.text) }) {
            new.id = old.id
            new.page = new.page ?? old.page
            new.book = old.book ?? new.book
        }
        return [new] + all.filter { $0.id != new.id }
    }
}

import Foundation

/// Cuts the running speech-recognition text of a meeting into pieces (a sentence, or what was said up to a pause)
/// and hands every word over exactly once.
///
/// The recognizer keeps rewriting what it wrote: it adds punctuation, changes the spacing, turns "이 년" into "2년",
/// revises the last word, and after a pause it may start the text all over. Counting characters therefore points
/// into the middle of a word sooner or later ("최고의" → "고의 2년", one-syllable pieces). So the position is kept
/// by content instead: the letters and digits that were handed over last are looked up again in every new text.
struct MeetingSegmenter {
    /// Without a sentence end, hand over at this length (cut at a word boundary)
    private static let maxPieceChars = 60
    /// Shorter pieces wait for more words
    private static let minPieceChars = 6
    /// A pause hands the rest over only with at least this many letters – "네" alone waits for the next words
    private static let minPauseLetters = 4
    /// At the end of a recognition a single syllable is dropped (noise far more often than a word)
    private static let minFinalLetters = 2
    /// So many handed-over letters are remembered to find the place again
    private static let anchorLetters = 12
    /// The beginning of the text: when it is a different one, the recognizer has started over
    private static let headLetters = 8
    /// Fewer letters than this are too few to search for or to compare
    private static let minSearchLetters = 4
    /// A Korean sentence ending cuts only after this many characters
    private static let minEndingChars = 12

    private static let sentenceEnds: Set<Character> = [".", "?", "!", "。", "？", "！"]
    /// Skipped at the start of a piece
    private static let leadingMarks: Set<Character> = [".", "?", "!", "。", "？", "！", ","]
    /// Korean on-device recognition often writes no punctuation: these word endings close a sentence.
    /// Two syllables on purpose – "요" alone would also cut after 필요, 중요, 개요
    private static let koreanEndings: [[Character]] = [
        "니다", "니까", "어요", "아요", "해요", "에요", "예요", "세요", "네요", "군요", "지요", "까요", "데요", "래요", "게요",
        "고요", "구요", "든요", "죠",
    ].map { Array($0) }

    private var chars: [Character] = []
    /// Offset in `chars` where the part that was not handed over yet begins
    private var restStart = 0
    /// Number of letters/digits of the current text that were handed over
    private var done = 0
    /// The last handed-over letters
    private var anchor: [String] = []
    /// The first letters of the last text, and how many letters it had
    private var head: [String] = []
    private var seen = 0

    /// A new recognition begins
    mutating func reset() {
        chars = []
        restStart = 0
        done = 0
        anchor = []
        head = []
        seen = 0
    }

    /// The recognizer delivered a new version of the text. Returns the pieces that are complete now
    mutating func update(_ text: String) -> [String] {
        let new = Array(text)
        let letters = Self.letterOffsets(new)
        let keys = letters.map { Self.key(new[$0]) }
        var pieces: [String] = []

        let oldRest = rest()
        let found = locate(new, letters: letters, keys: keys)
        // The text began anew: what was still waiting from the old one must not get lost
        if found.restarted, Self.letterCount(oldRest) >= Self.minFinalLetters { pieces.append(oldRest) }
        chars = new
        head = Array(keys.prefix(Self.headLetters))
        seen = keys.count

        var start = found.start
        while start < new.count, new[start].isWhitespace { start += 1 }
        restStart = start
        let fresh = Array(new[start...])
        guard fresh.count >= Self.minPieceChars, let cut = Self.cut(in: fresh) else { return pieces }
        let piece = String(fresh[...cut]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard piece.count >= Self.minPieceChars else { return pieces }
        mark(upTo: start + cut + 1, letters: letters, keys: keys)
        pieces.append(piece)
        return pieces
    }

    /// The speaker paused: the rest is handed over, unless it is only a syllable or two
    mutating func pause() -> [String] {
        flush(minLetters: Self.minPauseLetters)
    }

    /// The recognition ended: hand over what is left
    mutating func finish() -> [String] {
        let pieces = flush(minLetters: Self.minFinalLetters)
        reset()
        return pieces
    }

    // MARK: - Finding the place

    private func rest() -> String {
        String(chars[min(restStart, chars.count)...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private mutating func flush(minLetters: Int) -> [String] {
        let text = rest()
        guard Self.letterCount(text) >= minLetters else { return [] }
        let letters = Self.letterOffsets(chars)
        mark(upTo: chars.count, letters: letters, keys: letters.map { Self.key(chars[$0]) })
        return [text]
    }

    /// Everything before `offset` counts as handed over
    private mutating func mark(upTo offset: Int, letters: [Int], keys: [String]) {
        let count = letters.prefix(while: { $0 < offset }).count
        done = count
        anchor = Array(keys.prefix(count).suffix(Self.anchorLetters))
        restStart = offset
    }

    /// Where the not yet handed-over part begins in the new text
    private mutating func locate(_ new: [Character], letters: [Int], keys: [String]) -> (start: Int, restarted: Bool) {
        let length = anchor.count
        // Usual case: the handed-over part still ends at the same letters
        if done > 0, keys.count >= done, Array(keys[(done - length)..<done]) == anchor {
            return (Self.skipMarks(new, from: letters[done - 1] + 1), false)
        }
        // Spelling before it changed ("이 년" → "2년"): look for the same letters nearby
        if done > 0, length >= Self.minSearchLetters, keys.count >= length {
            let ends = (length...keys.count).filter { Array(keys[($0 - length)..<$0]) == anchor }
            if let end = ends.min(by: { abs($0 - done) < abs($1 - done) }) {
                done = end
                return (Self.skipMarks(new, from: letters[end - 1] + 1), false)
            }
        }
        // A different beginning: the recognizer started the text over
        let compared = min(head.count, keys.count)
        let misses = (0..<compared).filter { keys[$0] != head[$0] }.count
        if misses * 3 > compared, compared >= Self.minSearchLetters || keys.count * 2 < seen {
            done = 0
            anchor = []
            return (0, true)
        }
        done = min(done, keys.count)
        guard done > 0 else { return (0, false) }
        // The last handed-over words were revised: go on with the next whole word, never inside one
        var position = letters[done - 1] + 1
        while position < new.count, !new[position].isWhitespace { position += 1 }
        return (position, false)
    }

    // MARK: - Cutting

    /// Last place in `fresh` where a piece can end, as an index into `fresh`. The end always has more text after it:
    /// the last word may still change.
    private static func cut(in fresh: [Character]) -> Int? {
        let inner = fresh.indices.dropLast()
        if let sentence = inner.last(where: { sentenceEnds.contains(fresh[$0]) && fresh[$0 + 1].isWhitespace }) {
            return sentence
        }
        if let ending = inner.last(where: { $0 + 1 >= minEndingChars && fresh[$0 + 1].isWhitespace && endsSentence(fresh, at: $0) }) {
            return ending
        }
        guard fresh.count >= maxPieceChars else { return nil }
        return inner.last(where: { fresh[$0].isWhitespace })
    }

    private static func endsSentence(_ fresh: [Character], at index: Int) -> Bool {
        koreanEndings.contains { ending in
            index + 1 >= ending.count && Array(fresh[(index + 1 - ending.count)...index]) == ending
        }
    }

    private static func skipMarks(_ chars: [Character], from offset: Int) -> Int {
        var position = offset
        while position < chars.count, chars[position].isWhitespace || leadingMarks.contains(chars[position]) { position += 1 }
        return position
    }

    private static func isLetter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    private static func key(_ character: Character) -> String {
        String(character).lowercased()
    }

    /// Offsets of the letters and digits – spacing and punctuation don't count when comparing
    private static func letterOffsets(_ chars: [Character]) -> [Int] {
        chars.indices.filter { isLetter(chars[$0]) }
    }

    private static func letterCount(_ text: String) -> Int {
        text.filter(isLetter).count
    }
}

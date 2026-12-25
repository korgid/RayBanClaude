import Foundation

/// The user's wish (2026-12-26): everything the app says ends in "~요", never in "~니다". The instructions to the model say
/// so, but a model sometimes changes its tone in the middle of an answer. This puts the formal endings right just before
/// the text is spoken or shown: 됩니다 → 돼요, 어렵습니다 → 어려워요, 기준입니다 → 기준이에요.
///
/// - Only endings are touched ("~니다", "~니까" and "~십시오" at the end of a sentence, "~니다만").
/// - Text in quotation marks stays as it is: a law, an entry or a letter is read as it was written.
/// - A word whose stem is not certain stays formal. A wrong word would be worse than a formal one.
///
/// One value goes with one answer: a quotation may begin in one sentence and end in the next.
struct PoliteStyle {
    /// The mark that ends the quotation the text is in
    private var closing: Character?
    /// The end of the last quotation, for “기준”입니다
    private var quoted = ""

    /// A complete text
    static func polite(_ text: String) -> String {
        var style = PoliteStyle()
        return style.next(text)
    }

    /// The next piece of the same answer
    mutating func next(_ text: String) -> String {
        let characters = Array(text)
        var result = "", plain = ""
        for (index, character) in characters.enumerated() {
            if let end = closing {
                result.append(character)
                if character == end { closing = nil } else { quoted = String(quoted.suffix(Self.unitLength)) + String(character) }
            } else if let end = Self.quotes[character], !Self.isUnit(characters, at: index) {
                result += Self.convert(plain, after: quoted)
                (plain, quoted) = ("", "")
                result.append(character)
                closing = end
            } else {
                plain.append(character)
            }
        }
        let end = Self.convert(plain, after: quoted)
        if !plain.isEmpty { quoted = "" }
        return result + end
    }

    private static let unitLength = 3
    private static let quotes: [Character: Character] = [
        "\"": "\"", "'": "'", "“": "”", "‘": "’", "「": "」", "『": "』", "«": "»",
    ]

    /// An apostrophe or an inch mark: something stands directly in front of it (don't, 27")
    private static func isUnit(_ characters: [Character], at index: Int) -> Bool {
        guard index > 0, characters[index] == "'" || characters[index] == "\"" else { return false }
        let before = characters[index - 1]
        return before.isNumber || (before.isLetter && before.isASCII)
    }

    // MARK: - Sentence endings

    /// The word with the formal ending, and what stands behind it: the end of the sentence, a closing bracket, or "만".
    /// Example: "기준은 50ppm입니다. 다만" matches "50ppm입니다" – https://regex101.com/?regex=(%5CS%2B)(%EB%8B%88%EB%8B%A4%7C%EB%8B%88%EA%B9%8C)
    private static let formal = try? NSRegularExpression(
        pattern: "(\\S*[가-힣])(니다만(?![가-힣])|(?:니다|니까)(?=\\s*(?:[.!?。！？…~,;:)*\\]\\n]|$)|\\s+[-–—(\\p{So}]))")
    /// Example: "창문을 닫으십시오." matches "십시오" – https://regex101.com/?regex=%EC%8B%AD%EC%8B%9C%EC%98%A4
    private static let request = try? NSRegularExpression(pattern: "십시[오요](?![가-힣])")
    /// Example: "확인하시기 바랍니다." matches "시기 바랍니다" – https://regex101.com/?regex=%EC%8B%9C%EA%B8%B0%20%EB%B0%94%EB%9E%8D%EB%8B%88%EB%8B%A4
    private static let wish = try? NSRegularExpression(pattern: "시기\\s?바랍니다(?![가-힣])")

    private static func convert(_ text: String, after quoted: String) -> String {
        guard text.contains("니다") || text.contains("니까") || text.contains("십시") else { return text }
        var text = replace(wish, in: text, with: "세요")
        text = replace(request, in: text, with: "세요")
        guard let formal else { return text }
        let whole = text as NSString
        let matches = formal.matches(in: text, range: NSRange(location: 0, length: whole.length))
        return matches.reversed().reduce(text) { result, match in
            let before = whole.substring(to: match.range.location)
            let word = whole.substring(with: match.range(at: 1))
            let ending = whole.substring(with: match.range(at: 2))
            guard let polite = polite(word: word, before: before, quoted: match.range.location == 0 ? quoted : "", although: ending == "니다만") else { return result }
            return (result as NSString).replacingCharacters(in: match.range, with: polite)
        }
    }

    private static func replace(_ regex: NSRegularExpression?, in text: String, with new: String) -> String {
        guard let regex else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: new)
    }

    /// - word: up to the syllable before "니다" ("어렵습", "됩", "기준입")
    /// - quoted: the end of a quotation directly in front of the word
    private static func polite(word: String, before: String, quoted: String, although: Bool) -> String? {
        guard let last = word.last else { return nil }
        let stem = String(word.dropLast())
        if last == "습" { guard !stem.isEmpty else { return nil }
            return although ? stem + "지만" : consonant(stem)
        }
        guard let syllable = Syllable(last), syllable.final == Syllable.b else { return nil }
        let open = Syllable(syllable.initial, syllable.vowel)
        if last == "입", !isVerb(stem, before: before) {
            guard !stem.isEmpty || !quoted.isEmpty else { return nil }
            if although { return stem + "이지만" }
            // 할 것입니다 → 할 거예요
            if stem.hasSuffix("것") { return String(stem.dropLast()) + "거예요" }
            return stem + copula(after: stem.isEmpty ? quoted : stem)
        }
        if let known = special(stem: stem, last: last, before: before) {
            return although ? known.although.map { stem + $0 } : stem + known.polite
        }
        if although { return stem + String(open.character) + "지만" }
        return vowel(stem: stem, open: open)
    }

    // MARK: - "이다"

    /// Verbs that end in 이 look like "이다": 보입니다 → 보여요, but 정보입니다 → 정보예요
    private static func isVerb(_ stem: String, before: String) -> Bool {
        if ["보", "모", "쓰", "망설", "돋보", "엿보", "꼬"].contains(stem) { return true }
        if ["움직", "반짝", "쌓", "놓", "높", "붙", "먹", "끓", "섞", "꺾", "덮", "받아들", "끌어들", "기울", "깊숙"].contains(where: stem.hasSuffix) { return true }
        // 사용을 줄입니다 (reduces) – 한 줄입니다 (one line)
        let object = before.trimmingCharacters(in: .whitespaces)
        return ["줄", "들", "벌", "죽", "속", "녹", "숙"].contains(stem) && (object.hasSuffix("을") || object.hasSuffix("를"))
    }

    private static let batchimDigits: Set<Character> = ["0", "1", "3", "6", "7", "8"]
    private static let batchimLetters: Set<Character> = ["l", "m", "n", "r"]
    /// Units are read as a word: 5 m is 미터, 5 kg is 킬로그램
    private static let units = ["km": false, "cm": false, "mm": false, "m": false, "kg": true, "mg": true, "g": true, "db": true, "l": false, "ml": false, "ppm": true]

    /// 이에요 after a consonant, 예요 after a vowel
    private static func copula(after stem: String) -> String {
        let spoken = stem.reversed().drop { ")]’”'\"」』*".contains($0) }
        guard let last = spoken.first else { return "이에요" }
        if let syllable = Syllable(last) { return syllable.final == 0 ? "예요" : "이에요" }
        if batchimDigits.contains(last) { return "이에요" }
        if last.isNumber { return "예요" }
        let letters = String(String(spoken.prefix { $0.isLetter && $0.isASCII }).reversed()).lowercased()
        let afterNumber = spoken.dropFirst(letters.count).first.map { $0.isNumber || $0 == "/" } ?? false
        if afterNumber || letters == "ppm", let closed = units[letters] { return closed ? "이에요" : "예요" }
        if let letter = letters.last { return batchimLetters.contains(letter) ? "이에요" : "예요" }
        return "예요" // %, ℃, ㎡
    }

    // MARK: - Words with a form of their own

    private struct Known { let polite: String; var although: String? }

    private static func special(stem: String, last: Character, before: String) -> Known? {
        let whole = stem.isEmpty
        let object = before.trimmingCharacters(in: .whitespaces)
        switch last {
        case "십":
            // 마십니다 and 모십니다 are verbs, the rest is the respectful form
            if stem.hasSuffix("마") || stem.hasSuffix("모") || stem.hasSuffix("부") { return Known(polite: "셔요", although: "시지만") }
            return Known(polite: "세요", although: "시지만")
        case "닙": return stem.hasSuffix("아") ? Known(polite: "니에요", although: "니지만") : nil
        case "겁":
            if ["전화를", "시동을", "말을", "제동을"].contains(where: object.hasSuffix) { return Known(polite: "걸어요", although: "걸지만") }
            return whole ? Known(polite: "거예요", although: "거지만") : nil
        case "뭡": return Known(polite: "뭐예요", although: nil)
        case "듭": return Known(polite: "들어요", although: "들지만")
        case "압": return whole ? Known(polite: "알아요", although: "알지만") : nil
        case "엽": return Known(polite: "열어요", although: "열지만")
        case "멉": return Known(polite: "멀어요", although: "멀지만")
        case "놉": return Known(polite: "놀아요", although: "놀지만")
        case "팝": return Known(polite: "팔아요", although: "팔지만")
        case "풉": return Known(polite: "풀어요", although: "풀지만")
        case "돕": return Known(polite: "돌아요", although: "돌지만")
        case "뭅": return Known(polite: "물어요", although: "물지만")
        case "떱": return Known(polite: "떨어요", although: "떨지만")
        case "썹": return Known(polite: "썰어요", although: "썰지만")
        case "텁": return Known(polite: "털어요", although: "털지만")
        case "빱": return Known(polite: "빨아요", although: "빨지만")
        case "깝": return Known(polite: "깔아요", although: "깔지만")
        case "끕": return stem.hasSuffix("이") ? Known(polite: "끌어요", although: "끌지만") : nil
        case "법": return whole ? Known(polite: "벌어요", although: "벌지만") : nil
        case "빕": return whole ? Known(polite: "빌어요", although: "빌지만") : nil
        case "깁": return whole ? Known(polite: "길어요", although: "길지만") : nil
        case "웁": return whole ? Known(polite: "울어요", although: "울지만") : nil
        case "밉": return whole ? Known(polite: "밀어요", although: "밀지만") : nil
        case "붑": return whole ? Known(polite: "불어요", although: "불지만") : nil
        case "답": return whole ? Known(polite: "달아요", although: "달지만") : Known(polite: "대요", although: nil)
        case "삽":
            return whole && (object.hasSuffix("에") || object.hasSuffix("에서")) ? Known(polite: "살아요", although: "살지만") : nil
        case "랍": return stem.hasSuffix("이") ? Known(polite: "래요", although: nil) : nil
        default: return nil
        }
    }

    // MARK: - Stems that end in a vowel (됩니다, 보냅니다, 모릅니다)

    private static func vowel(stem: String, open: Syllable) -> String? {
        let previous = stem.last.flatMap(Syllable.init)
        let bright = previous.map { Vowel.bright.contains($0.vowel) } ?? false
        func with(_ vowel: Int) -> String { stem + String(Syllable(open.initial, vowel).character) }
        if open.character == "하" { return stem + "해요" }
        if open.character == "르" { return ruStem(stem, bright: bright) }
        switch open.vowel {
        case Vowel.a, Vowel.ae, Vowel.eo, Vowel.e, Vowel.yeo, Vowel.ya: return with(open.vowel) + "요"
        case Vowel.o: return with(Vowel.wa) + "요"
        case Vowel.u: return open.character == "푸" ? with(Vowel.eo) + "요" : with(Vowel.wo) + "요"
        case Vowel.i: return with(Vowel.yeo) + "요"
        case Vowel.oe: return with(Vowel.wae) + "요"
        case Vowel.eu: return with(bright ? Vowel.a : Vowel.eo) + "요"
        case Vowel.wi, Vowel.ui: return with(open.vowel) + "어요"
        default: return nil
        }
    }

    /// 다릅니다 → 달라요, 부릅니다 → 불러요, 따릅니다 → 따라요
    private static func ruStem(_ stem: String, bright: Bool) -> String? {
        let ending = bright ? "라요" : "러요"
        if ["따", "들", "치", "우러"].contains(where: stem.hasSuffix) { return stem + ending }
        // 이르다 is "early", "tell" or "reach", each with its own form; 푸르다 is alone with its form
        guard let last = stem.last, let syllable = Syllable(last), syllable.final == 0, last != "이", last != "푸" else { return nil }
        return String(stem.dropLast()) + String(Syllable(syllable.initial, syllable.vowel, Syllable.l).character) + ending
    }

    // MARK: - Stems that end in a consonant (있습니다, 어렵습니다, 그렇습니다)

    /// ㅂ, ㅅ and ㄷ change in these; the last syllable of the stem and what it becomes
    private static let bRegular: Set<Character> = ["입", "잡", "뽑", "씹", "좁", "접", "집", "꼽", "업"]
    private static let changed: [Character: String] = [
        "짓": "지어요", "낫": "나아요", "붓": "부어요", "잇": "이어요", "긋": "그어요", "젓": "저어요",
        "듣": "들어요", "걷": "걸어요", "묻": "물어요", "싣": "실어요", "뵙": "봬요",
    ]

    private static func consonant(_ stem: String) -> String? {
        guard let last = stem.last, let syllable = Syllable(last), syllable.final != 0 else { return nil }
        let front = String(stem.dropLast())
        if let form = changed[last] { return front + form }
        if stem.hasSuffix("깨닫") { return front + "달아요" }
        if syllable.final == Syllable.b, !bRegular.contains(last) {
            let open = front + String(Syllable(syllable.initial, syllable.vowel).character)
            return open + (stem == "돕" || stem == "곱" ? "와요" : "워요")
        }
        // 그렇습니다 → 그래요, 하얗습니다 → 하얘요; 좋습니다 and 넣습니다 are regular
        if syllable.final == Syllable.h, !["좋", "놓", "넣", "낳", "쌓", "닿", "찧", "땋"].contains(last) {
            let vowel = syllable.vowel == Vowel.ya ? Vowel.yae : Vowel.ae
            return front + String(Syllable(syllable.initial, vowel).character) + "요"
        }
        // 갔습니다 → 갔어요: the past always takes 어요
        return stem + (Vowel.bright.contains(syllable.vowel) && syllable.final != Syllable.ss ? "아요" : "어요")
    }

    // MARK: - Hangul syllables

    private enum Vowel {
        static let a = 0, ae = 1, ya = 2, yae = 3, eo = 4, e = 5, yeo = 6, o = 8, wa = 9, wae = 10, oe = 11
        static let u = 13, wo = 14, wi = 16, eu = 18, ui = 19, i = 20
        static let bright: Set<Int> = [a, ya, o]
    }

    /// A written syllable taken apart: 됩 = ㄷ + ㅚ + ㅂ
    private struct Syllable {
        static let l = 8, b = 17, ss = 20, h = 27
        private static let base = 0xAC00, last = 0xD7A3, vowels = 21, finals = 28
        let initial: Int, vowel: Int, final: Int

        init(_ initial: Int, _ vowel: Int, _ final: Int = 0) {
            (self.initial, self.vowel, self.final) = (initial, vowel, final)
        }

        init?(_ character: Character) {
            guard let scalar = character.unicodeScalars.first, (Self.base...Self.last).contains(Int(scalar.value)) else { return nil }
            let index = Int(scalar.value) - Self.base
            self.init(index / (Self.vowels * Self.finals), index / Self.finals % Self.vowels, index % Self.finals)
        }

        var character: Character {
            Character(Unicode.Scalar(UInt32(Self.base + (initial * Self.vowels + vowel) * Self.finals + final)) ?? " ")
        }
    }
}

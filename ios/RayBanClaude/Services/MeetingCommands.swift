import Foundation

/// Parts of the app that are kept in the code but not offered.
enum AppFeatures {
    /// Meeting listening ("회의듣기"). Was off on 2026-12-24: on the user's iPhone SE 3 (iOS 18) Apple's recognition wrote
    /// down nothing from the room. Back since the app brings its own recognition (`MeetingTranscriber`), which wrote
    /// down a recording of that room made with the same iPhone.
    static let meetingListening = true

    /// The user's choice of 2026-12-26: this app is the main one. It answers questions itself, and the Claude app is opened
    /// only when the user calls it (the day before, every conversation belonged to the Claude app).
    /// Left out: timers, alarms, reminders, calls and messages (Siri does them without a tap and without cost), notebooks,
    /// memory and modes. `false` brings them back.
    static let essentialsOnly = true
    /// YouTube playlists by voice: the user took them out on 2026-12-25 and wanted them back the same day
    static let youTube = true

    private static let essentialTools: Set<String> = [
        "phone_action", "home_work", "take_photo", "audio_output", "meeting", "open_claude", "web_search", "calendar",
        "kakao_talk", "claude_inbox", "nearby", "weather", "ask_claude", "reading",
    ]

    static func offers(tool: String) -> Bool {
        if tool == "meeting" { return meetingListening }
        return !essentialsOnly || essentialTools.contains(tool)
    }

    /// Actions of the tool `calendar`: an entry is saved only after the user's yes
    static func offers(calendarAction action: String) -> Bool { !essentialsOnly || ["read", "add", "save", "discard"].contains(action) }

    /// Actions of the tool `phone_action`
    static func offers(action: String) -> Bool {
        if action == "youtube" { return youTube }
        return !essentialsOnly || action == "navigate"
    }
}

/// The languages the live translation can be started for (the ones the app's recognition knows besides Korean)
enum InterpretLanguage: String, CaseIterable {
    case english = "en"
    case japanese = "ja"
    case chinese = "zh"
    case cantonese = "yue"

    /// For the recognition engine
    var code: String { rawValue }

    var korean: String {
        switch self {
        case .english: return "영어"
        case .japanese: return "일본어"
        case .chinese: return "중국어"
        case .cantonese: return "광둥어"
        }
    }

    var english: String {
        switch self {
        case .english: return "English"
        case .japanese: return "Japanese"
        case .chinese: return "Chinese"
        case .cantonese: return "Cantonese"
        }
    }

    /// How the user names it (without spaces, lower case)
    var words: [String] {
        switch self {
        case .english: return ["영어", "잉글리시", "english"]
        case .japanese: return ["일본어", "일본말", "일어", "japanese"]
        case .chinese: return ["중국어", "중국말", "북경어", "chinese", "mandarin"]
        case .cantonese: return ["광둥어", "광동어", "홍콩말", "cantonese"]
        }
    }

    /// The language named in what the user said ("일본어 번역 시작", or just "일본어" as the answer to the question)
    static func named(in text: String) -> InterpretLanguage? {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        return allCases.first { language in language.words.contains { compact.contains($0) } }
    }

    /// The answer to "어떤 언어를 번역할까요?": the language and nothing else. "영어로 메일 써 줘" is something new
    static func answer(in text: String) -> InterpretLanguage? {
        guard let language = named(in: text) else { return nil }
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        let bare = language.words.sorted { $0.count > $1.count }.reduce(compact) { $0.replacingOccurrences(of: $1, with: "") }
        // Example: "음 일본어로 번역해 줘" leaves "음로번역해줘" – https://regex101.com/?regex=%5E(%EC%9D%8C%7C%EC%96%B4)%3F
        return bare.range(of: "^(음|어|네|그럼|나는|이번엔|please)*(로|으로|를|을)?(요|이요|예요|이에요)?(실시간)?(번역|통역)?(을|를)?(시작)?(해)?(줘|줘요|주세요|요|부탁해|부탁해요|할게|할게요|please)?$", options: .regularExpression) != nil ? language : nil
    }
}

/// During a meeting the iPhone microphone hears the whole room – other people, a video, a loudspeaker. Something that
/// merely sounds like the wake word must never end the meeting: it ends only when the words say so themselves.
enum MeetingCommands {
    private static let meetingWords = ["회의", "미팅", "브리핑", "듣기", "meeting", "briefing"]
    private static let stopWords = ["종료", "끝", "그만", "중지", "멈춰", "멈춤", "정지", "꺼", "마쳐", "마칠", "stop", "end", "finish", "quit"]

    /// "회의듣기 종료", "회의 끝내 줘", "브리핑 그만", "stop the meeting" – a meeting word and a stop word, in a short command.
    /// A long sentence that happens to contain both is talk, not a command.
    /// - Parameter interpreting: live translation runs - then "실시간 번역 종료" / "통역 끝" end it as well. In a
    ///   meeting these words stay talk ("번역 끝났어요" is something people say about a document).
    static func asksToStop(_ text: String) -> Bool { asksToStop(text, interpreting: false) }

    static func asksToStop(_ text: String, interpreting: Bool) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters else { return false }
        let named = meetingWords.contains { compact.contains($0) } || (interpreting && interpretWords.contains { compact.contains($0) })
        return named && stopWords.contains { compact.contains($0) }
    }

    private static let interpretWords = ["통역", "번역", "interpret", "translat"]

    /// "실시간 번역 시작", "통역 시작", "실시간 통역": only interpretation, without explanations and checks.
    /// "이거 번역해 줘" is a question for Claude, not this command - it needs a start word or the bare name.
    static func asksToInterpret(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters, !stopWords.contains(where: { compact.contains($0) }) else { return false }
        guard interpretWords.contains(where: { compact.contains($0) }) else { return false }
        if interpretStartWords.contains(where: { compact.contains($0) }) || interpretAlone.contains(compact) { return true }
        // "일본어 번역", "영어 통역": the language and the word, nothing else
        guard let language = InterpretLanguage.named(in: text) else { return false }
        let bare = language.words.reduce(compact) { $0.replacingOccurrences(of: $1, with: "") }
        return interpretBare.contains(bare)
    }

    private static let interpretBare = ["번역", "통역", "실시간번역", "실시간통역"]

    private static let interpretStartWords = ["시작", "켜", "start", "begin"]
    private static let interpretAlone = ["실시간번역", "실시간통역", "통역모드", "번역모드", "동시통역"]

    private static let maxCommandLetters = 20

    /// "회의듣기 시작", "회의 들어 줘", "start the meeting": the meeting starts at once, without a detour through Claude.
    /// "듣기" alone is not enough: "듣기시작" opens the Claude app and "안경으로 듣기" moves the sound.
    static func asksToStart(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters, !stopWords.contains(where: { compact.contains($0) }) else { return false }
        guard startMeetingWords.contains(where: { compact.contains($0) }) else { return false }
        return startWords.contains { compact.contains($0) } || startAlone.contains(compact)
    }

    private static let startMeetingWords = ["회의", "미팅", "브리핑", "meeting", "briefing"]
    private static let startWords = ["시작", "켜", "들어", "start", "begin", "listen"]
    private static let startAlone = ["회의듣기", "회의브리핑", "미팅듣기"]

    /// What follows the wake word in a piece of the meeting: the command is its first sentence, the rest is talk again.
    /// The app's own recognition hands over up to twelve seconds at once – without this, everything said after
    /// "클로드야, 회의듣기 종료" in the same piece would count as part of the command.
    static func firstSentence(_ spoken: String) -> (command: String, rest: String) {
        guard let end = spoken.firstIndex(where: { sentenceEnds.contains($0) }) else { return (spoken, "") }
        let command = String(spoken[..<end]).trimmingCharacters(in: .whitespaces)
        let rest = String(spoken[spoken.index(after: end)...]).trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        return (command, rest)
    }

    /// What of the waiting talk can be judged now: everything up to the last sentence end. The rest waits for its
    /// own end – but not for ever: a speaker who never ends a sentence is judged after `maxUnfinishedLetters`.
    static func completeSentences(_ waiting: String) -> (ready: String, unfinished: String) {
        guard let last = waiting.lastIndex(where: { sentenceEnds.contains($0) }) else {
            return waiting.count >= maxUnfinishedLetters ? (waiting, "") : ("", waiting)
        }
        let rest = String(waiting[waiting.index(after: last)...]).trimmingCharacters(in: .whitespaces)
        guard rest.count < maxUnfinishedLetters else { return (waiting, "") }
        return (String(waiting[...last]), rest)
    }

    static let maxUnfinishedLetters = 120

    /// Speech in another language than Korean: it is interpreted. Korean with a few foreign terms in it ("MSDS는
    /// 지난달 TWA 기준으로") stays Korean; a sentence that is mostly not Hangul is foreign.
    static func isForeign(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let hangul = letters.filter { (0xAC00...0xD7A3).contains($0.value) || (0x3131...0x318E).contains($0.value) }.count
        return letters.count >= minForeignLetters && hangul * 2 < letters.count
    }

    private static let minForeignLetters = 4

    /// The interpreter's answer: `KO|<all of it>` and, when the voice is behind, `SAY|<short>`.
    /// An answer without the marks is taken as it is (better the Korean than nothing); `SKIP` is nothing.
    static func interpretation(_ answer: String) -> (whole: String, say: String) {
        let result = interpretation(answer, of: "")
        return (result.whole, result.say)
    }

    /// - Parameter fresh: what was sent as NEW. `REST|` names its last words when they are the beginning of a
    ///   sentence whose end has not been said yet: they are not interpreted now but go out again with the next
    ///   piece. It only counts when these really are the last words of `fresh` and not all of it.
    static func interpretation(_ answer: String, of fresh: String) -> (whole: String, say: String, rest: String) {
        let rows = answer.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        func body(_ mark: String) -> String {
            rows.filter { $0.uppercased().hasPrefix(mark) }.map { String($0.dropFirst(mark.count)).trimmingCharacters(in: .whitespaces) }
                .joined(separator: " ")
        }
        var whole = body("KO|")
        if whole.isEmpty {
            whole = rows.filter { !$0.uppercased().hasPrefix("SAY|") && !$0.uppercased().hasPrefix("REST|") }.joined(separator: " ")
        }
        if whole.uppercased() == "SKIP" { whole = "" }
        let say = body("SAY|")
        let named = body("REST|")
        let tail = compact(named), all = compact(fresh)
        let rest = !tail.isEmpty && tail.count < all.count && all.hasSuffix(tail) ? named : ""
        return (whole, say.isEmpty ? whole : say, rest)
    }

    /// Shorter pieces while another language is spoken. On with the first foreign piece, off again when
    /// Korean has come this many pieces in a row (one Korean word in between changes nothing).
    static func quickPace(was quick: Bool, koreanInARow: Int, foreign: Bool) -> Bool {
        foreign || (quick && koreanInARow < koreanPiecesToSlowDown)
    }

    static let koreanPiecesToSlowDown = 3

    /// An explanation or verdict that ends as a sentence ends. One that stops in the middle ("…종이 한 장을") was cut off.
    static func isWholeSentence(_ text: String) -> Bool {
        guard let last = text.trimmingCharacters(in: .whitespaces).last else { return false }
        return sentenceEnds.contains(last) || closers.contains(last)
    }

    private static let closers: Set<Character> = [")", "\"", "”", "'", "’", "」", "』"]

    /// The lines of the record with their spaces set right by the model - but only those that came back with every
    /// letter unchanged. Anything else (a corrected word, a missing line, a line too many) keeps its original.
    /// - Parameter answer: lines "<number>|<text>", numbered from 1 in the order of `originals`
    static func respacedLines(answer: String, originals: [String]) -> [String] {
        var result = originals
        answer.split(separator: "\n").forEach { line in
            let parts = line.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, let number = Int(parts[0].trimmingCharacters(in: .whitespaces)),
                  originals.indices.contains(number - 1) else { return }
            let text = parts[1].split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
            guard !text.isEmpty, text.filter({ !$0.isWhitespace }) == originals[number - 1].filter({ !$0.isWhitespace }) else { return }
            result[number - 1] = text
        }
        return result
    }

    private static let sentenceEnds: Set<Character> = [".", "?", "!", "。", "？", "！"]

    /// The microphone on the table can hear the app's own whisper from the glasses. Such a piece is the app's
    /// voice coming back, not the meeting: it would be written down and explained once more.
    /// - Parameter whispers: what the app said in the last moments
    static func isEcho(_ piece: String, of whispers: [String]) -> Bool {
        let heard = compact(piece)
        guard heard.count >= minEchoLetters else { return false }
        // A piece of sound can hold the end of one whisper and the beginning of the next: all of them in a row count too
        let said = whispers.map(compact)
        return (said + [said.joined()]).contains { said in
            guard said.count >= minEchoLetters else { return false }
            if said.contains(heard) { return true }
            // Recognition changes a letter here and there: most of the piece's letter pairs come from the whisper
            let pairs = zip(heard, heard.dropFirst()).map { String([$0, $1]) }
            let known = pairs.filter { said.contains($0) }.count
            return known * 10 >= pairs.count * 7
        }
    }

    private static let minEchoLetters = 6

    private static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// Whispers are spoken one after the other. When more than this is already waiting, a new one is only shown:
    /// an explanation that arrives half a minute late talks over the next point
    static let maxWhisperBacklog: TimeInterval = 6
    private static let lettersPerSecond: Double = 6
    private static let whisperLeadIn: TimeInterval = 0.6

    /// About how long the iPhone voice needs for this sentence
    static func speakingTime(_ text: String) -> TimeInterval {
        whisperLeadIn + Double(compact(text).count) / lettersPerSecond
    }
}

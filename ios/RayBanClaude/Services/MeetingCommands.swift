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

    /// As the answer to the app's question only: "일본", "중국 말이요"
    private var countries: [String] {
        switch self {
        case .english: return ["미국말", "영국말", "미국", "영국"]
        case .japanese: return ["일본"]
        case .chinese: return ["중국"]
        case .cantonese: return ["홍콩", "광둥", "광동"]
        }
    }

    /// The language named in what the user said ("일본어 번역 시작", or just "일본어" as the answer to the question)
    static func named(in text: String) -> InterpretLanguage? {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        return allCases.first { language in language.words.contains { compact.contains($0) } }
    }

    /// "프랑스어", "독일어로요": a language the recognition does not know
    static func isUnknown(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        // Example: "음 프랑스어로요" – https://regex101.com/?regex=%5E%28%EC%9D%8C%7C%EC%96%B4%29%3F
        return compact.range(of: "^(음|어|그럼)?(프랑스|불|독일|독|스페인|베트남|태국|러시아|이탈리아|아랍|인도네시아|몽골|포르투갈|힌디|튀르키예|터키|우즈베크|네덜란드|스위스)(어|말)?(로|으로|를)?(요|이요|예요|번역해줘|통역해줘)?$", options: .regularExpression) != nil
    }

    /// The answer to "어떤 언어를 번역할까요?": the language and nothing else. "영어로 메일 써 줘" is something new
    static func answer(in text: String) -> InterpretLanguage? {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard let language = named(in: text) ?? allCases.first(where: { $0.countries.contains(where: compact.contains) }) else { return nil }
        let bare = (language.words + language.countries).sorted { $0.count > $1.count }.reduce(compact) { $0.replacingOccurrences(of: $1, with: "") }
        // Example: "음 일본어로 번역해 줘" leaves "음로번역해줘" – https://regex101.com/?regex=%5E(%EC%9D%8C%7C%EC%96%B4)%3F
        return bare.range(of: "^(음|어|네|그럼|나는|이번엔|please)*(말|거|꺼)?(로|으로|를|을)?(요|이요|예요|이에요)?(실시간)?(번역|통역)?(을|를)?(시작)?(해)?(줘|줘요|주세요|요|부탁해|부탁해요|할게|할게요|please)?$", options: .regularExpression) != nil ? language : nil
    }
}

/// During a meeting the iPhone microphone hears the whole room – other people, a video, a loudspeaker. Something that
/// merely sounds like the wake word must never end the meeting: it ends only when the words say so themselves.
enum MeetingCommands {
    private static let stopWords = ["종료", "끝", "그만", "중지", "멈춰", "멈춤", "정지", "꺼", "마쳐", "마칠", "stop", "end", "finish", "quit"]

    /// The whole piece has to be the command. Before, a meeting word and a stop word anywhere in it were enough: "회의 끝나고
    /// 밥 먹자", "회의록 꺼내 주세요" or, in a live translation of English, "attend the meeting" (it holds "end") ended everything.
    /// Examples: 이제회의듣기좀종료해줘, 회의끝내자 – https://regex101.com/?regex=%5E%28%EC%9D%B4%EC%A0%9C%7C%EA%B7%B8%EB%9F%BC%29*
    private static let stopLead = "^(음|어|자|네|이제|그럼|그러면|여기서|오늘|지금|민자야?|클로드야?|hey|ok|okay|please)*"
    private static let stopMiddle = "(듣기|내용|브리핑|모드|기능)?(는|은|를|을|도|이제|여기서|여기까지|좀|다)*"
    private static let stopEnd = "(종료|끝|중지|정지|그만|멈춤|멈춰|꺼|마쳐|마치|마칠|마칩|끝내|끝낼|끝냅|그만듣기|그만들어|듣지마|그만해|그만하)(하|해|할|합|시켜|으로|야|이야|입니다|이에요|들을)?(줘|주세요|줄래|줄래요|주실래요|게|게요|래|래요|자|요|시다|도돼|도돼요|라|겠습니다|겠어요|버려)?(요)?$"
    private static let englishStop = "^(ok|okay|please|now|and)*(stop|end|finish|quit)(the|this|listeningtothe)?(meeting|briefing|interpretation|interpreting|translation|translating|livetranslation|meetingbriefing|meetinglistening)(now|please)*$"

    private static func isStop(_ compact: String, names: String) -> Bool {
        compact.range(of: stopLead + "(실시간|라이브)?(" + names + ")" + stopMiddle + stopEnd, options: .regularExpression) != nil
            || compact.range(of: englishStop, options: .regularExpression) != nil
    }

    /// The recognition writes "회의듣기 종류" or "회의 듣기 종요" for the spoken command: one or two wrong letters in one of the
    /// long names, which nobody says in a meeting
    private static let soundsLikeStop = ["회의듣기종료", "회의듣기종료해줘"]
    private static let soundsLikeEndOfTranslation = ["실시간번역종료", "실시간번역종료해줘", "실시간통역종료"]
    private static let stopSlips = 2

    /// "회의듣기 종료", "회의 끝내 줘", "브리핑 그만", "stop the meeting" – a meeting word and a stop word, in a short command.
    /// A long sentence that happens to contain both is talk, not a command.
    /// - Parameter interpreting: live translation runs - then "실시간 번역 종료" / "통역 끝" end it as well. In a
    ///   meeting these words stay talk ("번역 끝났어요" is something people say about a document).
    static func asksToStop(_ text: String) -> Bool { asksToStop(text, interpreting: false) }

    static func asksToStop(_ text: String, interpreting: Bool) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxStopLetters else { return false }
        if isStop(compact, names: "회의|미팅|브리핑" + (interpreting ? "|번역|통역|동시통역" : "")) { return true }
        // Too short for a guess: "회의 중요" is two letters away from "회의 종료"
        let heard = OwnVoice.letters(compact)
        let known = soundsLikeStop + (interpreting ? soundsLikeEndOfTranslation : [])
        return known.contains { OwnVoice.distance(heard, OwnVoice.letters($0)) <= stopSlips } && !startWords.contains { compact.contains($0) }
    }

    /// The same said while nothing is running: it needs no question to Claude
    static func asksToStopAnything(_ text: String) -> Bool { asksToStop(text, interpreting: true) }

    private static let interpretWords = ["통역", "번역", "interpret", "translat"]

    /// "실시간 번역 시작", "통역 시작", "실시간 통역": only interpretation, without explanations and checks.
    /// "이거 번역해 줘" is a question for Claude, not this command - it needs a start word or the bare name.
    static func asksToInterpret(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters, !stopWords.contains(where: { compact.contains($0) }) else { return false }
        guard interpretWords.contains(where: { compact.contains($0) }), !isQuestion(compact) else { return false }
        if interpretStartWords.contains(where: { compact.contains($0) }) || interpretAlone.contains(compact) { return true }
        if interpretPlease.contains(compact) { return true }
        // "일본어 번역", "영어 통역": the language and the word, nothing else
        guard let language = InterpretLanguage.named(in: text) else { return false }
        let bare = language.words.reduce(compact) { $0.replacingOccurrences(of: $1, with: "") }
        // "일본어 통역해 줘": somebody is about to speak. "일본어로 통역해 줘" would be the other direction, which this app does not do
        return interpretBare.contains(bare) || interpretPlease.contains(bare)
    }

    private static let interpretPlease: Set<String> = ["통역해줘", "통역해주세요", "통역해", "통역부탁해", "통역부탁해요", "통역좀해줘", "실시간통역해줘", "실시간번역해줘", "실시간으로번역해줘", "실시간으로통역해줘"]

    /// "회의 시작 시간이 언제야", "번역 어떻게 시작해", "회의 시작하기 전에 알려 줘": about it, not the command
    private static let questionParts = ["언제", "몇시", "몇분", "시간", "어떻게", "방법", "왜", "누가", "누구", "뭐", "무엇", "무슨", "어디", "전에", "뒤에", "후에", "다음에", "하면", "되면",
                                        "했어", "했나", "됐어", "됐나", "인지", "는지", "지마", "말고", "말아", "알려", "파일", "회의록", "기록", "들어와", "들어가", "들어온", "들어간", "들어있", "when", "how", "why", "what"]
    private static func isQuestion(_ compact: String) -> Bool {
        let words = compact.replacingOccurrences(of: "실시간", with: "") // holds "시간"
        return questionParts.contains { words.contains($0) }
    }

    private static let interpretBare = ["번역", "통역", "실시간번역", "실시간통역"]

    private static let interpretStartWords = ["시작", "켜", "start", "begin"]
    private static let interpretAlone = ["실시간번역", "실시간통역", "통역모드", "번역모드", "동시통역"]

    private static let maxCommandLetters = 20
    private static let maxStopLetters = 28

    /// "회의듣기 시작", "회의 들어 줘", "start the meeting": the meeting starts at once, without a detour through Claude.
    /// "듣기" alone is not enough: "듣기시작" opens the Claude app and "안경으로 듣기" moves the sound.
    static func asksToStart(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters, !stopWords.contains(where: { compact.contains($0) }) else { return false }
        guard startMeetingWords.contains(where: { compact.contains($0) }), !isQuestion(compact) else { return false }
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
    /// - Parameter interpreting: in a live translation "No.", "はい" or "同意" is an answer that has to be known, too
    static func isForeign(_ text: String, interpreting: Bool = false) -> Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let hangul = letters.filter { (0xAC00...0xD7A3).contains($0.value) || (0x3131...0x318E).contains($0.value) }.count
        if interpreting, hangul == 0 { return letters.count >= minLettersInterpreting }
        return letters.count >= minForeignLetters && hangul * 2 < letters.count
    }

    private static let minForeignLetters = 4
    private static let minLettersInterpreting = 2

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

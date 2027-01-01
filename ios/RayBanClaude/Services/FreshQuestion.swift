import Foundation

/// Questions that need today's web: films to see, news, prices, changed laws. The Claude app searches within the user's
/// subscription, this app pays for every search - so the app asks "동구에게 물어볼까요?" first (user, 2026-12-26).
/// Judgement only, checked before every build (Checks/Fresh). What is not understood here goes to the model, which has
/// the tool `ask_claude` for the same question.
enum FreshQuestion {
    // MARK: - Does it need a search?

    private static let maxLetters = 60
    /// Changing by itself, whenever it is asked
    private static let alwaysFresh = "뉴스|속보(?!이|여)|박스오피스|상영작|상영 ?중|개봉작|개봉 ?예정|환율|(?<!이번 |다음 |지난 |이번|다음|지난|매)주가|코스피|코스닥|나스닥|비트코인|(?<![가-힣])유가(?!족|증권|공자|읍|면)|기름값|휘발유|금값|금 ?시세|로또|경기 ?(결과|일정)|순위표|입법 ?예고|행정 ?예고"
    private static let now = "최근|최신|요즘|요새|지금|현재|오늘|어제|이번 ?(주|달|주말|시즌)|이달|올해|올 ?(겨울|봄|여름|가을)|새로 ?나온|신작"
    /// Only together with a word for now
    private static let changing = "영화|드라마|예능|넷플릭스|공연|전시|콘서트|뮤지컬|축제|행사|베스트셀러|신간|(?<![가-힣])책(?!상|임|갈피)|노래|(?<!우선)(?<!우선 )순위|소식|이슈|사건|사고(?! ?(싶|파|보니))|시세|가격|금리|물가|대통령|선거|경기(?!도|가 ?(안|나쁘|좋))|시즌"
    /// "영화 추천해 줘" means one that can be seen now
    private static let screen = "(영화|드라마|예능).{0,12}(추천|볼 ?만한|뭐 ?볼|재미있는|재밌는)|(추천|볼 ?만한|재미있는|재밌는).{0,6}(영화|드라마|예능)"
    private static let older = "옛날|고전|예전|\\d{2,4}년대|명작"
    /// The wording in force can be known, a change has to be looked up
    private static let law = "((?<![방문비])법|령|규칙|고시|기준|규정|지침|개정).{0,14}(개정|바뀐|바뀌|변경|시행일|언제부터|새로)"
    private static let request = "알려|추천|뭐|무엇|어때|어떤|얼마|있어|있나|있을까|찾아|검색|말해|들려|얘기해|읽어|언제|어떻게|몇|누구|누가|이겼|바뀌었|바뀐|됐|궁금|볼 ?만한|\\?|(뉴스|속보|환율|주가|순위|박스오피스|기름값|소식)$"
    /// Meant for something this app has itself, for a text that is to be written, or for something in view
    private static let otherMeaning = "사진|화면|일정|스케줄|회의|기록|메모|카톡|메일|문자|번역|통역|영어|중국어|독일어|일본어|문장|써 ?줘|작성|무슨 ?뜻|뜻이|의미|이란|란 ?뭐|틀어|재생|유튜브|안내|근처|주변|날씨|할 ?일|이거|이것|이게|저거|저것|저게|요금|봤어|봤는데|보고 ?왔"

    static func needsSearch(_ spoken: String) -> Bool {
        let text = spoken.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= maxLetters, has(request, in: text), !has(otherMeaning, in: text) else { return false }
        if has(alwaysFresh, in: text) || has(law, in: text) { return true }
        if has(older, in: text) { return false }
        return has(screen, in: text) || has(now, in: text) && has(changing, in: text)
    }

    private static func has(_ pattern: String, in text: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }

    // MARK: - "네가 찾아 줘"

    /// The recognition writes 네가 as 니가, 내가 or 너가
    private static let hereWords = "(네|니|내|너)가 ?(직접 ?|그냥 ?|한 ?번 ?|좀 ?)*(찾|검색|알아 ?봐|답해|대답해)|^(아니 ?|그럼 ?)?(네|니|너)가 .{1,14}(찾아|검색해) ?(줘|봐)|(직접|여기서) ?(찾아|검색|알아 ?봐|답해|대답해)"
    /// "내가 찾아볼게": the person does it
    private static let ownDoing = "(할게|볼게|찾을게|볼래|할래|하지 ?마|지 ?마|지마)"

    /// The user wants this app to search, whatever it costs
    static func wantsHere(_ spoken: String, names: CallNames = .current) -> Bool {
        let text = spoken.lowercased()
        guard !has(ownDoing, in: text) else { return false }
        let own = NSRegularExpression.escapedPattern(for: names.own.lowercased())
        return has(hereWords, in: text) || has("\(own)(가|이가) ?(직접 ?)?(찾|검색|알아 ?봐|답해|대답해)", in: text)
    }

    // MARK: - The question to the user

    enum Way: Equatable {
        /// "동구에게 물어볼까요?"
        case claude
        /// The Claude app cannot be opened now (locked, or another app in front): "제가 찾아볼까요?"
        case here
    }

    struct Offer: Equatable {
        let question: String
        let way: Way
        let at: Date
        /// Said without the API: the model does not know about it yet
        let byApp: Bool

        static let life: TimeInterval = 120
        func isOpen(at now: Date) -> Bool { now.timeIntervalSince(at) < Self.life }
    }

    static func line(_ way: Way, korean: Bool, names: CallNames = .current) -> String {
        switch way {
        case .claude: return korean ? "\(names.claude)에게 물어볼까요?" : "Shall I ask \(names.claude)?"
        case .here: return korean ? "지금은 \(names.claude)\(object(names.claude)) 열 수 없어요. 제가 찾아볼까요?" : "\(names.claude) cannot be opened right now. Shall I search myself?"
        }
    }

    private static func object(_ name: String) -> String { CallNames.endsInConsonant(name) ? "을" : "를" }

    enum Reply: Equatable { case openClaude, searchHere, no }

    private static let yes: Set<String> = [
        "네", "넵", "넹", "예", "옙", "응", "어", "음", "네네", "응응", "엉", "내", "4", // the last two: how the recognition may write a lone "네"
        "그래", "그래요", "그래줘", "좋아", "좋아요", "그럼", "물론", "당연하지", "맞아", "물어봐", "물어봐줘", "물어봐주세요",
        "봐", "봐줘", "줘", "주세요", "그렇게", "해", "해줘", "해주세요", "부탁해", "부탁해요", "열어", "열어줘", "오케이", "ok", "okay", "yes", "yeah", "sure", "please",
    ]
    private static let noStart: Set<String> = ["아니", "아니야", "아니요", "아니오", "아뇨", "아냐", "싫어", "됐어", "됐어요", "괜찮아", "괜찮아요", "취소", "취소해", "필요", "필요없어", "안", "하지마", "물어보지", "나중에", "no", "nope"]
    private static let noRest: Set<String> = ["해도", "돼", "돼요", "마", "말고", "하지", "없어", "없어요", "할게", "할래", "물어봐도", "그냥"]
    /// Both the whole sentence: "찾아 줘" after the question is said to this app
    private static let search = "^((아니|아니야|아니요|아뇨|네|응|그냥|좀) ?)*(찾아|검색해|검색|알아 ?봐)( ?봐)?( ?(줘|줘요|주세요|봐줘))?$"
    private static let claudeWanted = "물어|열어|불러|한테|에게|연결|켜"

    /// nil: something else was said, and the offer is over
    static func reply(_ spoken: String, to way: Way, names: CallNames = .current) -> Reply? {
        let words = words(spoken)
        let text = words.joined(separator: " ")
        // The question itself, heard back, is no answer to it
        guard !words.isEmpty, text.count <= maxLetters, !has("까요", in: text) else { return nil }
        if wantsHere(text, names: names) || has(search, in: text) { return .searchHere }
        let refused = has("말고|지 ?마", in: text)
        let compact = words.joined()
        let called = [CallNames.compact(names.claude), "클로드", "claude"].contains { compact.contains($0) }
        if called, !refused, compact.count <= maxCalledLetters, names.isClaudeAlone(compact) || has(claudeWanted, in: text) || words.dropFirst().allSatisfy(yes.contains) { return .openClaude }
        if words.allSatisfy({ noStart.contains($0) || noRest.contains($0) }) || called && refused { return .no }
        if words.allSatisfy(yes.contains) { return way == .claude ? .openClaude : .searchHere }
        return nil
    }

    private static let maxCalledLetters = 16

    // MARK: - As fast as possible after "네"

    /// While the answer to the question is awaited. After "네" every second of silence is too long, so it is passed on
    /// at once instead of after the usual pause (2.5 s); and the end of the question itself, still in the microphone,
    /// is no answer.
    struct Awaited {
        let offer: Offer
        let line: String
        var names = CallNames.current

        /// Long enough to tell "네" from "네가 찾아 줘", which is spoken in one breath
        static let afterYes: TimeInterval = 0.6
        /// "동구에게 물어봐": "… 말고" may follow
        static let afterReply: TimeInterval = 1

        /// "어" is left out here: it is also how one begins to think
        private static let clearYes: Set<String> = ["네", "넵", "넹", "예", "옙", "네네", "응", "응응", "엉", "내", "4", "그래", "그래요", "좋아", "좋아요", "오케이", "ok", "okay", "yes", "yeah", "sure"]
        /// Said into the question, while the app's own voice is still in the air: only what cannot be a piece of it
        private static let unmistakable: Set<String> = ["네", "넵", "네네", "응", "응응", "그래", "좋아"]

        func isClearYes(_ heard: String) -> Bool {
            let words = FreshQuestion.words(heard)
            return words.first.map(Self.clearYes.contains) == true && words.allSatisfy(FreshQuestion.yes.contains)
        }

        /// nil: the usual pause, there may be more to come ("아니" … "네가 찾아 줘")
        func pause(after heard: String, at now: Date = Date()) -> TimeInterval? {
            guard offer.isOpen(at: now) else { return nil }
            if isClearYes(heard) { return Self.afterYes }
            switch FreshQuestion.reply(heard, to: offer.way, names: names) {
            case .openClaude, .searchHere: return Self.afterReply
            case .no, nil: return nil
            }
        }

        /// The yes that was said while the question was still being spoken
        func yesInside(_ heard: String, at now: Date = Date()) -> String? {
            guard offer.isOpen(at: now), let last = FreshQuestion.words(heard).last, Self.unmistakable.contains(last) else { return nil }
            return last
        }

        /// Takes the question off the beginning: "물어볼까요 네" → "네", "볼까요" → ""
        func withoutQuestion(_ heard: String) -> String {
            let words = heard.split(whereSeparator: \.isWhitespace).map(String.init)
            let own = OwnVoice.letters(line)
            let echoed = stride(from: words.count, to: 0, by: -1).first { count in
                let start = OwnVoice.compact(words.prefix(count).joined())
                guard start.count >= Self.echoLetters, start != CallNames.compact(names.claude) else { return start == "요" }
                // More words follow: then only the end of the question can be in front of them ("동구에게 물어봐" is the user)
                guard count == words.count || start.hasSuffix("까요") || start.hasSuffix("까") else { return false }
                let letters = OwnVoice.letters(start)
                // The end of the question may be misheard by a letter; anything else has to be exactly a piece of it:
                // "물어봐" is one letter away from "물어볼" and is an answer
                return String(own).contains(String(letters)) || start.hasSuffix("까요") && OwnVoice.occurs(letters, in: own)
            }
            return words.dropFirst(echoed ?? 0).joined(separator: " ")
        }

        private static let echoLetters = 2
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}

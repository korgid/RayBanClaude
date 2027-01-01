import Foundation

/// What can happen between the first and the last page of a book, and what the app says and does then (user, 2026-12-31).
/// Decisions only, without camera or voice: checked before every build (ios/Checks/Reading).
struct ReadingPages: Equatable {
    /// Compared with the pages that were read before
    enum Place: Equatable {
        /// The next pages, or nothing that could be said about it
        case fine
        case already([Int])
        case skipped([Int])
        /// Turned back to a page that was not read
        case back(Int)
    }

    private(set) var read: [Int] = []
    private(set) var last: [Int] = []
    private static let remembered = 400
    /// More pages in between: another place was opened on purpose, or it is another book
    private static let mostSkipped = 6
    private static let largest = 3000

    init(read: [Int] = [], last: [Int] = []) { (self.read, self.last) = (read, last) }

    /// "N|118|119", "N|?|119"; empty when no number was seen or the two do not go together (one was misread)
    static func numbers(in line: String) -> [Int]? {
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, parts[0].uppercased() == "N" else { return nil }
        let found = parts.dropFirst().prefix(2).map { Int($0) }
        let numbers = found.compactMap { $0 }.filter { (1...largest).contains($0) }
        guard found.count == 2 else { return numbers }
        if numbers.count == 2 { return numbers[1] == numbers[0] + 1 ? numbers : [] }
        // One of two open pages has no number (a picture, a new chapter): it follows from the other
        guard let one = numbers.first else { return [] }
        return found[0] == nil ? [one - 1, one].filter { $0 > 0 } : [one, one + 1]
    }

    static func numbers(inAnswer text: String) -> [Int] {
        text.split(whereSeparator: \.isNewline).lazy.compactMap { numbers(in: String($0)) }.first ?? []
    }

    func place(of new: [Int]) -> Place {
        guard let first = new.first, let before = last.last else { return .fine }
        if new.allSatisfy(read.contains) { return .already(new) }
        if first > before + 1, first - before - 1 <= Self.mostSkipped { return .skipped(Array((before + 1)..<first)) }
        if let end = new.last, end < (last.first ?? before) { return .back(first) }
        return .fine
    }

    mutating func finished(_ pages: [Int]) {
        guard !pages.isEmpty else { return }
        read = Array((read.filter { !pages.contains($0) } + pages).suffix(Self.remembered))
        last = pages
    }

    /// The same pages are to be read once more on purpose
    mutating func forget(_ pages: [Int]) {
        read.removeAll(where: pages.contains)
        if last == pages { last = [] }
    }
    mutating func forgetLast() { forget(last) }

    /// For the end of a reading: "158쪽부터 163쪽까지", "158쪽과 159쪽"; pages far apart are not a stretch
    static func covered(_ pages: [Int]) -> String {
        let runs = pages.sorted().reduce(into: [[Int]]()) { runs, page in
            if let last = runs.last?.last, page <= last + 1 { runs[runs.count - 1].append(page) } else { runs.append([page]) }
        }
        return runs.map { $0.count > 2 ? named($0) + "까지" : named($0) }.joined(separator: ", ")
    }

    /// "118쪽과 119쪽", "120쪽", "120쪽부터 123쪽"
    static func named(_ pages: [Int]) -> String {
        guard let first = pages.first, let last = pages.last, first != last else { return pages.first.map { "\($0)쪽" } ?? "" }
        return pages.count == 2 ? "\(first)쪽과 \(last)쪽" : "\(first)쪽부터 \(last)쪽"
    }
}

/// Why nothing could be read on a picture; every reason has its own advice. Never "closer": the user cannot hold the book closer
enum ReadingTrouble: String, CaseIterable {
    case noBook = "NOBOOK", dark = "DARK", covered = "COVERED", cutOff = "CUT", blurred = "BLURRED"

    /// "UNREADABLE|DARK"
    static func named(in answer: String) -> ReadingTrouble? {
        let words = answer.uppercased()
        guard words.contains("UNREADABLE") else { return nil }
        return allCases.first { words.contains("UNREADABLE|" + $0.rawValue) }
    }

    var korean: String {
        switch self {
        case .noBook: return "사진에 책이 없어요. 다시 찍어야 해요. 책을 봐 주세요."
        case .dark: return "너무 어두워서 다시 찍어야 해요. 불을 밝혀 주세요."
        case .covered: return "글이 가려져서 다시 찍어야 해요. 책 위의 손을 잠깐 치워 주세요."
        case .cutOff: return "책이 사진 밖으로 잘려서 다시 찍어야 해요. 책 가운데를 봐 주세요."
        case .blurred: return "사진이 흐려서 다시 찍어야 해요. 잠깐 움직이지 말아 주세요."
        }
    }

    var english: String {
        switch self {
        case .noBook: return "There is no book on the picture, I have to take it again. Please look at the book."
        case .dark: return "It is too dark, I have to take it again. Please switch a light on."
        case .covered: return "The text is covered, I have to take it again. Please move your hand away for a moment."
        case .cutOff: return "The book is cut off, I have to take it again. Please look at the middle of the book."
        case .blurred: return "The picture is blurred, I have to take it again. Please hold still for a moment."
        }
    }
}

/// Where text of the page is missing on the picture (user, 2027-01-01: the whole page, not only its lower end)
enum ReadingEdge: String, CaseIterable {
    case bottom, top, left, right, covered

    private var name: String {
        switch self {
        case .bottom: return "아래쪽"
        case .top: return "위쪽"
        case .left: return "왼쪽"
        case .right: return "오른쪽"
        case .covered: return "손에 가린 곳"
        }
    }

    private static func sorted(_ edges: Set<ReadingEdge>) -> [ReadingEdge] { allCases.filter(edges.contains) }

    /// What helps. Never "closer". Cut off on both sides, only farther away helps
    static func advice(_ edges: Set<ReadingEdge>) -> String {
        let far = edges.isSuperset(of: [.bottom, .top]) || edges.isSuperset(of: [.left, .right])
        let hand = edges.contains(.covered) ? "글 위의 손가락을 조금 비켜 주세요." : nil
        let turn = far ? "책을 조금 멀리 들어 주세요." : sorted(edges).compactMap { edge -> String? in
            switch edge {
            case .bottom: return "고개를 조금 숙여 주세요."
            case .top: return "고개를 조금 들어 주세요."
            case .left: return "고개를 왼쪽으로 조금 돌려 주세요."
            case .right: return "고개를 오른쪽으로 조금 돌려 주세요."
            case .covered: return nil
            }
        }.joined(separator: " ")
        return [turn, hand].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "책 아래쪽이 잘렸어요. 다시 찍어야 해요. …"
    static func again(_ edges: Set<ReadingEdge>, byHand: Bool = false) -> String {
        let cut = sorted(edges).filter { $0 != .covered }.map(\.name)
        let what = cut.isEmpty ? "글이 손에 가렸어요." : "책 \(cut.joined(separator: "과 "))이 잘렸어요."
        if byHand { return "\(what) 다시 찍어야 해요. \(edges == [.covered] ? advice(edges) : "책 전체가 보이게 조금 멀리서 찍어 주세요.")" }
        return "\(what) 다시 찍어야 해요. \(advice(edges))"
    }

    /// Read all the same: which part was missing
    static func missing(_ edges: Set<ReadingEdge>, side: String, byHand: Bool = false) -> String {
        "\(side) \(sorted(edges).map(\.name).joined(separator: "과 "))은 사진에 없어서 보이는 데까지만 읽었어요. \(byHand ? "책 전체가 보이게 조금 멀리서 찍으면 돼요." : advice(edges)) “다시 찍어 줘”라고 하시면 다시 읽을게요."
    }
}

/// Another sound (the alert of a message, Siri, a call) has taken the reading's: when may it go on by itself?
/// iOS does not always say that the sound is free again (user, 2027-01-01: a notification came and the reading stopped for good)
struct SoundReturn: Equatable {
    let takenAt: Date
    private(set) var quietSince: Date?

    /// This app is in front and nothing else is playing
    static let inFront: TimeInterval = 1.5
    /// In front, whatever else is playing: the user is looking at the book's page
    static let inFrontAnyway: TimeInterval = 3
    /// Behind another app or a locked screen, when iOS says nothing: the user may be talking to the Claude app just then
    static let away: TimeInterval = 10
    static let again: TimeInterval = 2

    init(takenAt: Date) { self.takenAt = takenAt }

    /// Asked several times a second
    mutating func mayGoOn(at now: Date, othersPlay: Bool, isInFront: Bool) -> Bool {
        if othersPlay { quietSince = nil } else if quietSince == nil { quietSince = now }
        let gone = now.timeIntervalSince(takenAt)
        if isInFront, gone >= (othersPlay ? Self.inFrontAnyway : Self.inFront) { return true }
        return quietSince.map { now.timeIntervalSince($0) >= Self.away } ?? false
    }

    /// iOS did not give the sound: a little later once more
    mutating func failed(at now: Date) { self.quietSince = now.addingTimeInterval(Self.again - Self.away) }
}

/// Where the last reading stopped: "이어서 읽어 줘" goes on there, also the next day
struct ReadingBookmark: Codable, Equatable {
    var sentences: [String]
    var terms: [String]
    var read: [Int]
    var last: [Int]
    /// One thing learned, said when the reading goes on another day
    var recap: String?
    /// A sentence that goes on overleaf, also when that page is read on another day
    var openEnd: String?

    var isEmpty: Bool { sentences.isEmpty && last.isEmpty }
}

/// What the user wants the reading to do, understood by its meaning and not by fixed words (user, 2027-01-01: "맥락이 맞으면
/// 명령에 따르는 것으로"). The usual ways to say it are understood here, at once and without cost; everything else goes to Claude,
/// which has the same list as the tool `reading`. Both end in the words of a command that the app knows.
enum ReadingWish: String, CaseIterable {
    case start, stop, pause, goOn = "go_on", again, explain, nextPage = "next_page", photograph, severalPages = "several_pages", pagesDone = "pages_done"
    case slower, faster, explainSlower = "explain_slower", explainFaster = "explain_faster", shorterPauses = "shorter_pauses", longerPauses = "longer_pauses"
    case readAndExplain = "read_and_explain", explainAfterPage = "explain_after_page", readOnly = "read_only", explainOnly = "explain_only", readMyself = "read_myself"
    case level, explainDelay = "explain_delay", pictureWait = "picture_wait", showPicture = "show_picture", resumeBook = "resume_book"

    /// - Parameter value: a level, minutes or seconds
    /// - Returns: nil when the value is missing or makes no sense
    func command(value: String? = nil) -> String? {
        let number = value.flatMap { Int($0.filter(\.isNumber)) }
        switch self {
        case .start: return "독서시작"
        case .stop: return "독서종료"
        case .pause: return Self.pauseWords
        case .goOn: return "계속 읽어 줘"
        case .again: return "다시 읽어 줘"
        case .explain: return "설명 시작"
        case .nextPage: return "다음 페이지"
        case .photograph: return "페이지 분석해 줘"
        case .severalPages: return "여러 쪽 찍어 줘"
        case .pagesDone: return "다 찍었어"
        case .slower: return "조금 천천히 읽어 줘"
        case .faster: return "더 빨리 읽어 줘"
        case .explainSlower: return "설명은 더 천천히 해 줘"
        case .explainFaster: return "설명은 더 빨리 해 줘"
        case .shorterPauses: return "마침표에서 더 짧게 쉬어 줘"
        case .longerPauses: return "마침표에서 더 길게 쉬어 줘"
        case .readAndExplain: return "설명은 읽으면서 바로 해 줘"
        case .explainAfterPage: return "설명은 한 쪽 다 읽고 해 줘"
        case .readOnly: return "전체 읽기만 해 줘"
        case .explainOnly: return "설명만 해 줘"
        case .readMyself: return "직접 읽기 시작"
        case .level: return value.map { "설명 수준을 \($0)으로 바꿔 줘" }.flatMap { ReadingPlanner.level(askedBy: $0) == nil ? nil : $0 }
        case .explainDelay: return number.map { $0 == 0 ? "바로 설명해 줘" : "\($0)분 뒤에 설명해 줘" } ?? "내가 원할 때 설명해 줘"
        case .pictureWait: return number.map { "촬영 시간 \($0)초로 바꿔 줘" }
        case .showPicture: return "페이지 사진 보여 줘"
        case .resumeBook: return "이어서 읽어 줘"
        }
    }

    /// Has no command of its own: only while a question is open "잠깐만" is an answer
    static let pauseWords = "독서 잠깐 멈춰 줘"

    private static let longest = 26
    /// Words of a question about the book: "군주가 왜 전쟁을 그만뒀어"
    private static let asking = "(왜|뭐|뭘|뭔|무슨|무엇|누구|누가|어떻게|어디|언제|얼마|몇|뜻|의미|이유|차이)"
    private static let please = "(줘|줘요|주세요|줄래|줄래요|주실래요|줄수있어|줄수있어요|봐|봐요|자|래|래요|게|게요|고싶어|고싶어요|겠어|겠어요|면돼|도돼|도돼요|해|해요|까|까요|됐어|됐어요|야겠다|야겠어|부탁해|부탁해요)"
    private static let book = "(독서|책|읽기|읽는거|읽는것|낭독|책읽기)"

    /// Only while a book is being read, and only what is none of the exact commands (`ReadingPlanner.isExactCommand`).
    /// nil = not certain: a wrong command in the middle of a book is worse than a moment of waiting
    /// (examples: 오늘은여기까지만읽자, 너무빨라 and 아까그부분다시읽어줄래, https://regex101.com)
    static func of(_ text: String) -> ReadingWish? {
        let words = ReadingPlanner.compact(text).replacingOccurrences(of: "^(민자야|저기|있잖아|그럼|그러면|음|어|아|자)", with: "", options: .regularExpression)
        func has(_ pattern: String) -> Bool { words.range(of: pattern, options: .regularExpression) != nil }
        guard (2...longest).contains(words.count), !has(asking), !ReadingPlanner.asksToShowPicture(text) else { return nil }
        // "독서종료" as the recognition writes it when it is not sure
        if has("^(독서|독소|독사|덕서|도서)(를|을|는|은|좀|이제)*(종료|종류|종로|정료|종려|종뇨|종요)(해|할게|할래|하자|시켜|시켜줘|줘|해줘|해주세요|할까|부탁해)?(요)?$") { return .stop }
        let explains = has("(설명|풀이)")
        if has("(속도|말|읽|너무|좀|조금|더|설명).*(천천히|느리게|느긋|늦춰|줄여)|너무(빨라|빠른|빠르)|^(천천히|느리게)") , !has("(쉬어|쉼|마침표)") { return explains ? .explainSlower : .slower }
        if has("(속도|말|읽|너무|좀|조금|더|설명).*(빨리|빠르게|올려|높여)|너무(느려|느린|느리)|^빠르게"), !has("(쉬어|쉼|마침표|넘어|넘겨|찍)") { return explains ? .explainFaster : .faster }
        // Something is explained: which passage, and whether instead of reading, is for Claude to find out
        if explains {
            return has("^(지금|이제)?(까지)?(이쪽|이페이지|지금까지|여기까지|읽은|방금읽은|이번쪽).*(설명|풀이).*\(please)$") && !has("(말고|없이|그만|빼)") ? .explain : nil
        }
        if has("(사진|페이지|쪽|장|책).*(다시|새로|또).*(찍|촬영).*\(please)$") || has("^(다시|새로|또|한번더|한장더).*(찍|촬영).*\(please)$") { return .photograph }
        if has("^(이제|자)?(다음|뒷|뒤)(쪽|장|페이지).*(넘|가|읽|찍|보).*") || has("(책장|페이지|쪽|장|책)(을|를)?(막|방금|이제|다)?넘겼") || has("^(이제|방금|막|다)넘겼") { return .nextPage }
        if has("^(이제|그럼|다시|자)*(계속|이어서|마저|하던대로|진행)(해서|책)?(쭉)?(읽|들|하|해|가|진행).*") && has("\(please)$") { return .goOn }
        if has("^(\(book)(은|는|를|을)?)?(잠깐|잠시|잠깐만|잠시만|조금|좀|조금만|일단)(만|동안)?(\(book)(은|는|를|을)?)?(만)?(멈춰|멈추|중지|정지|쉬|쉴|기다|조용|스톱|있어|그대로)") || has("^(화장실|전화좀|물좀).*(올게|갔다|받|마시)") || has("^(이따가|이따|조금있다|조금있다가)(다시|마저)?(읽|듣|하)") { return .pause }
        if has("(다시|한번더|또한번|처음부터|되돌려|못들었|놓쳤).*(읽|들려|말해|낭독|부탁)") && has("\(please)$") || has("^(방금|아까|앞에)?(거|것|말|부분|문장)?(을|를)?(잘)?(못들었|놓쳤)") { return .again }
        let ends = "(그만|종료|끝내|끝낼|끝낸|끝마|마칠|마치|마무리|중단|접자|접을|덮을|덮자|꺼줘|끌게|끄자|관둘)"
        if has("\(book).*\(ends)") && (has("\(please)$") || has("(그만|종료|마무리|중단)$")) { return .stop }
        if has("^(오늘은|오늘|이제|일단)*(여기까지|그만)(만)?(읽|하|할|듣|들을|볼|보|끝|마|해)") && has("\(please)$") || has("^(오늘은|이제)(여기까지|그만|끝)(만)?(요)?$") { return .stop }
        return nil
    }

    /// Meant for the reading, but how is for Claude to find out: "아까 그 목소리 말고 설명 좀 줄여서 해 줘"
    static func seems(_ text: String) -> Bool {
        let words = ReadingPlanner.compact(text)
        return words.range(of: "(책|독서|읽|설명|페이지|쪽|사진|찍|촬영|속도|수준|쉼)", options: .regularExpression) != nil
            && words.range(of: "(줘|줘요|주세요|줄래|줄래요|주실래요|하자|읽자|할래|할래요|할게|할게요|싶어|싶어요|바꿔|바꾸자|멈춰|그만|말아|말아요|마)$", options: .regularExpression) != nil
    }

    /// For the tool: what each name does
    static let explained = """
        start = begin a reading; stop = end it; pause = be quiet for a while, the book stays open; go_on = read on; again = the page or the last sentence once more; \
        explain = explain what was read, now; next_page = the page has been turned, photograph the new one; photograph = take this page anew; several_pages = photograph several pages first; \
        pages_done = all of them are photographed; slower, faster = reading speed; explain_slower, explain_faster = only the explanations; shorter_pauses, longer_pauses = between sentences; \
        read_and_explain = read aloud with explanations in between; explain_after_page = read aloud, explanations at the end of the page; read_only = read aloud without explanations; \
        explain_only = no reading aloud; read_myself = the person reads; level = for whom it is explained (value); explain_delay = minutes until the explanation (value; 0 = at once, no value = only when asked); \
        picture_wait = seconds before a picture (value); show_picture = the last picture on the screen; resume_book = go on where the last reading ended
        """
}

import Foundation

/// Commands this app understands by itself: done at once, without the Claude API and without cost (user, 2026-12-25).
/// Judgement only, checked before every build (Checks/FreeCommands).
///
/// Rule: the whole sentence has to be understood. A word left over, a reference ("거기", "두 번째") or a second wish means
/// nil, and Claude is asked as before - a wrong destination is worse than two cents.
enum FreeCommand: Equatable {
    enum Goal: Equatable {
        case registered(PlacePlanner.Kind)
        /// An address or a name, as spoken
        case named(String)
        /// The place of the next calendar entry
        case nextEntry
        /// A place the user saved through the Claude app (`InboxPlanner.Place.id`)
        case saved(String)
    }

    enum Days: Equatable {
        /// 0 = today, 1 = tomorrow …
        case day(Int)
        /// First and last day, counted from today, with the words for the answer
        case span(from: Int, to: Int, name: String)
        /// Only the next entry that is not over
        case next
    }

    /// `travel` and `navigator` are the values of the tool `phone_action`
    case route(Goal, travel: String?, navigator: String?)
    case playlist(String, shuffle: Bool)
    case askPlaylist
    case calendar(Days)
    case sendMeetingSummary(today: Bool)
    /// The latest summary, read out
    case readMeetingSummary(today: Bool)
    case weather(WeatherQuestion)
    /// "이번 달 요금 얼마야": what the API has cost so far
    case costs
    /// "지금 몇 시야", "오늘 무슨 요일이야": the iPhone knows
    case clock, date
    /// "고마워", "잘 자": an answer without cost
    case thanks, goodNight
    case tasks
    case savedPlaces
    /// Only says the address
    case savedAddress(String)

    static func of(_ spoken: String, playlists: [String], saved: [InboxPlanner.Place] = [], now: Date, calendar: Calendar) -> FreeCommand? {
        let text = clean(spoken)
        guard !text.isEmpty, text.count <= maxLetters else { return nil }
        if let question = WeatherQuestion.of(text, now: now, calendar: calendar) { return .weather(question) }
        if matches(text, costQuestion) { return .costs }
        // Example: "지금 몇 시야" – https://regex101.com/?regex=%5E(%EC%A7%80%EA%B8%88%20%3F)%3F%EB%AA%87%20%3F%EC%8B%9C
        if matches(text, "((지금|현재) ?)?((몇 ?시)(야|예요|지|니|인지 ?(알려|말해) ?줘|쯤 ?됐어|나 ?됐어)?|시간 ?(알려|말해) ?줘)") { return .clock }
        if matches(text, "(오늘(이|은)? ?)((며칠|몇 ?일|무슨 ?요일|몇 ?월 ?며칠)(이야|이지|이에요|이니|인지 ?(알려|말해) ?줘)?|날짜(가|는)? ?((알려|말해) ?줘|뭐야)?)") { return .date }
        if matches(text, "((정말|진짜|너무|아주) ?)*(고마워|고맙다|고맙습니다|감사해|감사합니다|땡큐|수고했어|수고했다|수고했어요|고생했어|잘했어)(요)?") { return .thanks }
        if matches(text, "(잘 ?자|잘 ?자요|굿 ?나잇|안녕히 ?주무세요|좋은 ?밤)") { return .goodNight }
        return summary(text) ?? days(text, now: now, calendar: calendar).map { .calendar($0) } ?? inbox(text, saved: saved, now: now)
            ?? playlist(text, names: playlists) ?? route(text, saved: saved, now: now)
    }

    private static let maxLetters = 60
    private static let costQuestion = "((오늘|이번 ?달|지금까지) ?)?((api|에이피아이|클로드|앱) ?)?(요금|비용)(이|은|을|를)? ?(얼마 ?(야|썼어|나왔어|들었어|쓴 ?거야)|알려 ?줘|말해 ?줘)(요)?|(이번 ?달|지금까지) ?((api|에이피아이|앱) ?)?요금"

    // MARK: Spelling

    /// Endings the recognition writes in many ways, and polite forms of the same request.
    /// Example: "해 주세요", "해줄래요", "해조" – https://regex101.com/?regex=%ED%95%B4%5Cs*(%EC%A3%BC%EC%84%B8%EC%9A%94%7C%EC%A4%84%EB%9E%98%EC%9A%94%3F%7C%EC%A1%B0)
    private static let spellings: [(pattern: String, with: String)] = [
        ("[.,!?~…\"'“”‘’]", " "), ("\\s+$", ""),
        ("\\s*(주세요|주십시오|주실래요|주실래|주시겠어요|줄래요|줄래|주라|줘요|줘봐|줘 봐|줄 수 있어요|줄 수 있어|줄 수 있나요|줄 수 있니)(?=\\s|$)", "줘"),
        ("(?<=해)\\s*(조|죠|져|주)(?=\\s|$)", "줘"),
        ("안네", "안내"), ("길\\s*안내", "길안내"),
        ("내비게이션|네비게이션|네비", "내비"),
        ("스케쥴|스캐줄", "스케줄"),
        ("카카오\\s+(?=맵|내비|톡)", "카카오"), ("카카오톡", "카톡"),
        ("유투브|유트브", "유튜브"), ("플레이\\s*리스트|재생\\s+목록", "재생목록"),
        ("지브로|집으러", "집으로"),
        ("(뭐예요|뭐에요|뭐죠|뭐지|뭔가요|뭐니)$", "뭐야"), ("(?<=일정 |약속 )없(어요|지|죠|나|니|나요)$", "없어"), ("(있어요|있나요|있죠|있지|있나|있니|있습니까)$", "있어"),
        ("(돼요|되나요|되지|되죠|되니|됩니까|돼 있어)$", "돼"), ("(언제예요|언제에요|언제지|언제죠|언제인가요)$", "언제야"),
        ("\\s+", " "),
    ]
    /// Said before the command without a meaning of their own
    private static let openers = "^((헤이 )?클로드야?|음+|어+|아+|자|저기|저기요|그럼|그러면|이제|지금|바로|빨리|얼른|그냥|나|나를|나 좀|부탁인데)\\s+"

    static func clean(_ spoken: String) -> String {
        var text = spellings.reduce(spoken.lowercased()) { $0.replacingOccurrences(of: $1.pattern, with: $1.with, options: .regularExpression) }
            .trimmingCharacters(in: .whitespaces)
        while let range = text.range(of: openers, options: .regularExpression) { text.removeSubrange(range) }
        return text
    }

    private static func compact(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }

    private static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: "^(\(pattern))$", options: .regularExpression) != nil }

    /// Takes the pattern out of the text; nil when it is not in there
    static func take(_ pattern: String, from text: inout String) -> String? {
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        let found = String(text[range]).trimmingCharacters(in: .whitespaces)
        text.replaceSubrange(range, with: " ")
        text = text.split(separator: " ").joined(separator: " ")
        return found
    }

    // MARK: "회의 요약 카톡으로 보내 줘"

    private static func summary(_ text: String) -> FreeCommand? {
        let what = "((지난|방금|최근|마지막|오늘) ?)?(들은 |한 |했던 )?회의 ?(듣기 ?)?(의 |기록 ?|내용 ?)?요약(본|한 ?거|한 ?것| ?내용)?(을|를)?"
        let to = "(나한테 |내 |나에게 )?카톡(으로|에|로)?"
        let read = "(좀 ?)?(다시 ?)?(읽어 ?줘|들려 ?줘|알려 ?줘|말해 ?줘|보여 ?줘)"
        if matches(text, "\(what) ?\(read)") || matches(text, "((지난|방금|최근|마지막|오늘) ?)?회의록(을)? ?\(read)") { return .readMeetingSummary(today: text.contains("오늘")) }
        let send = "(좀 ?)?(보내 ?줘|보내|전송해 ?줘|전송|남겨 ?줘)"
        guard matches(text, "\(what) ?(좀 )?\(to) ?\(send)") || matches(text, "\(to) \(what) ?\(send)") else { return nil }
        return .sendMeetingSummary(today: text.contains("오늘"))
    }

    // MARK: "오늘 일정 알려 줘"

    private static let calendarWord = "(일정|스케줄|캘린더)"
    private static let tell = "(알려 ?줘|말해 ?줘|얘기해 ?줘|이야기해 ?줘|읽어 ?줘|들려 ?줘|확인해 ?줘|확인|보여 ?줘|브리핑해 ?줘|정리해 ?줘|뭐야|뭐 ?있어|뭐가 ?있어|뭐뭐 ?있어|있어|어떻게 ?돼|어때)"
    private static let weekdays: [Character: Int] = ["월": 0, "화": 1, "수": 2, "목": 3, "금": 4, "토": 5, "일": 6]
    private static let week = 7

    private static func days(_ text: String, now: Date, calendar: Calendar) -> Days? {
        if matches(text, "다음 ?(일정|스케줄)(이|은|을)? ?(좀 )?(\(tell)|언제야|몇 ?시야)?") { return .next }
        var rest = text
        let day = take("^(오늘|내일 ?모레|내일|모레|글피|(이번 ?|다음 ?주 ?|다음 ?)?주말|(이번 ?주|다음 ?주) ?([월화수목금토일]요일)?|[월화수목금토일]요일|(\\d{1,2}월 ?)?\\d{1,2}일)(의|에는|에|엔|은|는)?(?=\\s|\(calendarWord)|$)", from: &rest)
        let list = "((내|제|나의|구글|전체|무슨) ?)*\(calendarWord)(이|은|을|를)? ?((좀|다|전부|모두|한번) ?)*\(tell)?"
        guard matches(rest, list) || (day != nil && matches(rest, "(무슨 ?)?(약속|일정|스케줄)?(이|은)? ?(뭐가? ?)?(있어|없어|잡힌 ?거 ?있어)")) else { return nil }
        guard let day else {
            // "일정" alone, or "일정 있어": too little to know the day - except when it is asked for plainly
            return matches(rest, ".*(알려|말해|읽어|들려|브리핑해) ?줘") ? .day(0) : nil
        }
        return offsets(of: day.replacingOccurrences(of: " ", with: ""), now: now, calendar: calendar)
    }

    private static let recentDays = 60

    static func offsets(of word: String, now: Date, calendar: Calendar) -> Days? {
        // Monday = 0: "이번 주" ends on Sunday
        let today = (calendar.component(.weekday, from: now) + 5) % week
        let named = weekdays.first { word.contains("\($0.key)요일") }?.value
        if word.hasPrefix("오늘") { return .day(0) }
        if word.hasPrefix("내일모레") || word.hasPrefix("모레") { return .day(2) }
        if word.hasPrefix("내일") { return .day(1) }
        if word.hasPrefix("글피") { return .day(3) }
        if word.hasPrefix("다음주말") || word.hasPrefix("다음주주말") { return .span(from: week + 5 - today, to: week + 6 - today, name: "다음 주말") }
        if word.hasPrefix("이번주말") || word.hasPrefix("주말") { return .span(from: max(0, 5 - today), to: 6 - today, name: "이번 주말") }
        if word.hasPrefix("이번주") {
            guard let named else { return .span(from: 0, to: 6 - today, name: "이번 주 남은") }
            return .day(named - today)
        }
        if word.hasPrefix("다음주") {
            guard let named else { return .span(from: week - today, to: 2 * week - 1 - today, name: "다음 주") }
            return .day(named - today + week)
        }
        if let named { return .day((named - today + week) % week) }
        // "28일", "12월 28일": the next one from today on
        let numbers = word.split { !$0.isNumber }.compactMap { Int($0) }
        guard let dayNumber = numbers.last else { return nil }
        let start = calendar.startOfDay(for: now)
        let wanted = DateComponents(month: numbers.count > 1 ? numbers[0] : nil, day: dayNumber)
        if calendar.component(.day, from: start) == dayNumber, numbers.count == 1 || calendar.component(.month, from: start) == numbers[0] { return .day(0) }
        guard (1...31).contains(dayNumber), let date = calendar.nextDate(after: start, matching: wanted, matchingPolicy: .strict),
              let distance = calendar.dateComponents([.day], from: start, to: date).day else { return nil }
        // "12월 28일" said on January 2nd is the one just gone, not the one in twelve months
        if numbers.count > 1, let last = calendar.nextDate(after: start, matching: wanted, matchingPolicy: .strict, direction: .backward),
           let gone = calendar.dateComponents([.day], from: last, to: start).day, gone <= recentDays { return .day(-gone) }
        return .day(distance)
    }

    // MARK: "할 일 알려 줘", "한빛상사 주소 알려 줘"

    private static func inbox(_ text: String, saved: [InboxPlanner.Place], now: Date) -> FreeCommand? {
        let ask = "(이|가|은|는|을|를)? ?((좀|다|전부|모두) ?)*\(tell)"
        if matches(text, "((내|나의|남은|미리 ?알림에? ?(있는|남은)?|클로드(에서|에|가)? ?(저장한|적어 ?둔|말한)?) ?)*(할 ?일|미리 ?알림)( ?목록)?\(ask)") { return .tasks }
        if matches(text, "((클로드(에서|에|가)?|안경 ?앱(에|에서)?|내가) ?)*(저장한|저장된|저장해 ?둔) ?(주소|장소|곳)(들)?( ?목록)?\(ask)") { return .savedPlaces }
        var rest = text
        guard take(" ?주소(가|는|를|은)? ?(좀 ?)?(\(tell)|어디야)$", from: &rest) != nil, let place = InboxPlanner.find(rest, in: saved, now: now) else { return nil }
        return .savedAddress(place.id)
    }

    // MARK: "유튜브 좋아하는 연주곡 틀어 줘"

    private static let play = "(틀어 ?줘|틀어|틀자|재생해 ?줘|재생해|재생|재생 ?시작|켜 ?줘|켜|열어 ?줘|들려 ?줘|시작해 ?줘|듣자|부탁해)$"

    private static let shuffleWords = "(^|\\s)(섞어서|섞어|랜덤으로|랜덤|셔플로|셔플|무작위로)(?=\\s|$)"

    private static func playlist(_ text: String, names: [String]) -> FreeCommand? {
        var rest = text
        let youTube = take("(^|\\s)유튜브(에서|로|의|를)?(?=\\s|$)", from: &rest) != nil
        let list = take("(^|\\s)재생목록(에서|으로|을)?(?=\\s|$)", from: &rest) != nil
        let shuffle = take(shuffleWords, from: &rest) != nil
        let plays = take(play, from: &rest) != nil
        _ = take("(^|\\s)좀(?=\\s|$)", from: &rest)
        guard plays || (youTube && rest.isEmpty) else { return nil }
        if rest.isEmpty { return youTube || list ? .askPlaylist : nil }
        return match(rest, names: names).map { .playlist($0, shuffle: shuffle) }
    }

    /// The answer to "어떤 재생목록을 재생할까요?": just a name, with or without "틀어 줘"
    static func playlistAnswer(_ spoken: String, names: [String]) -> FreeCommand? {
        var rest = clean(spoken)
        let shuffle = take(shuffleWords, from: &rest) != nil
        _ = take(play, from: &rest)
        _ = take("(^|\\s)재생목록(을|으로)?(?=\\s|$)", from: &rest)
        return (match(rest, names: names) ?? match(rest.replacingOccurrences(of: "(으로|로|이요|요)$", with: "", options: .regularExpression), names: names))
            .map { .playlist($0, shuffle: shuffle) }
    }

    private static let minPartLetters = 2
    /// A part this long is enough, however long the name is: "연주곡" for "좋아하는 연주곡"
    private static let minClearLetters = 3
    private static let minLettersForSlip = 4
    /// Letters (jamo) the recognition may have got wrong: "연주곡" heard as "연주국"
    private static let maxSlips = 2

    /// One registered playlist, or nil when none or several fit
    static func match(_ spoken: String, names: [String]) -> String? {
        var wanted = compact(spoken)
        guard !wanted.isEmpty else { return nil }
        if let same = names.first(where: { compact($0) == wanted }) { return same }
        if let last = wanted.last, "을를".contains(last) {
            wanted.removeLast()
            if let same = names.first(where: { compact($0) == wanted }) { return same }
        }
        guard wanted.count >= minPartLetters else { return nil }
        let part = names.filter { compact($0).contains(wanted) && (wanted.count >= minClearLetters || wanted.count * 2 >= compact($0).count) }
        if part.count == 1 { return part[0] }
        guard part.isEmpty, wanted.count >= minLettersForSlip else { return nil }
        let slips = names.filter { name in
            let name = compact(name)
            // "연주곡 2" is not a misheard "연주곡 1"
            return name.count >= minLettersForSlip && name.filter(\.isNumber) == wanted.filter(\.isNumber) && distance(name, wanted) <= maxSlips
        }
        return slips.count == 1 ? slips[0] : nil
    }

    /// Edit distance between the single letters of the syllables
    private static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a.decomposedStringWithCanonicalMapping.unicodeScalars), b = Array(b.decomposedStringWithCanonicalMapping.unicodeScalars)
        return a.enumerated().reduce(Array(0...b.count)) { row, letter in
            b.enumerated().reduce(into: [letter.offset + 1]) { next, other in
                next.append(min(next[other.offset] + 1, row[other.offset + 1] + 1, row[other.offset] + (letter.element == other.element ? 0 : 1)))
            }
        }.last ?? 0
    }

    // MARK: "회사로 가자", "서울역까지 길 안내해 줘"

    private static let request = "( ?(좀|한번|바로))? ?(해 ?줘|해|하자|시작해 ?줘|시작해|시작|부탁해|부탁|켜 ?줘|켜|틀어 ?줘|찍어 ?줘|찾아 ?줘|알려 ?줘|보여 ?줘|열어 ?줘)?$"
    /// Says that a route is meant, whatever the destination is called
    private static let routeWords = ["(까지 )?가는 ?길(을|로)? ?(좀 )?(길안내|안내|알려 ?줘|찾아 ?줘|보여 ?줘)\(request)", "길안내(를)?\(request)", "내비(를)?\(request)",
                                     "길 ?(을 |좀 )?찾아 ?줘$", "길 ?찾기\(request)"]
    /// "집으로 가는 길", "대구역 걸어가는 길" - not "집에 가는 길" (where somebody is) and not "돌아가는 길"
    private static let wayAlone = "(?<=\\S)(?<!에)(까지)? (걸어 ?)?가는 ?길$"
    /// Means a route only together with "까지" or "로"
    private static let guide = "안내(를)?\(request)"
    /// Everyday words: enough for home, work, an address, or a name that can only be a place
    private static let go = " ?(좀 ?)?(가자|가 ?줘|가 ?보자|갈래|데려다 ?줘|데려가 ?줘|출발하자|출발해 ?줘|출발해|출발)$"

    private static let onFoot = "(^|\\s)(걸어서|도보로|도보)(?=\\s|$)"
    private static let byTransit = "(^|\\s)(버스로|지하철로|전철로|대중교통으로|대중교통|버스 타고|지하철 타고)(?=\\s|$)"
    private static let byCar = "(^|\\s)(차로|자동차로|자가용으로|차 타고|운전해서)(?=\\s|$)"

    private enum Strength { case route, guide, go }

    private static func route(_ text: String, saved: [InboxPlanner.Place], now: Date) -> FreeCommand? {
        var rest = text
        let map = take("(^|\\s)카카오맵(으로|에서)?(?=\\s|$)", from: &rest) != nil
        let navi = take("(^|\\s)(카카오내비(로|에서)?|내비로)(?=\\s|$)", from: &rest) != nil
        guard !(map && navi) else { return nil }

        let strength: Strength
        if routeWords.contains(where: { take($0, from: &rest) != nil }) {
            strength = .route
        } else if take(guide, from: &rest) != nil {
            strength = .guide
        } else if take(go, from: &rest) != nil {
            strength = .go
        } else if take(wayAlone, from: &rest) != nil {
            strength = .go
        } else if map || navi {
            strength = .guide // "카카오내비로 집"
        } else {
            return nil
        }
        let ways = [("walk", onFoot), ("transit", byTransit), ("car", byCar)].filter { take($0.1, from: &rest) != nil }.map(\.0)
        guard ways.count <= 1, let goal = savedGoal(rest, saved, now) ?? goal(rest, strength) else { return nil }
        return .route(goal, travel: ways.first, navigator: map ? "kakaomap" : (navi ? "kakaonavi" : nil))
    }

    /// Before anything else is guessed: a place the user saved. Home and work stay what they are.
    private static func savedGoal(_ words: String, _ saved: [InboxPlanner.Place], _ now: Date) -> Goal? {
        if let (name, _) = withoutParticle(words), PlacePlanner.kind(named: name) != nil { return nil }
        return InboxPlanner.find(words, in: saved, now: now).map { .saved($0.id) }
    }

    private static func goal(_ words: String, _ strength: Strength) -> Goal? {
        guard let (name, marked) = withoutParticle(words) else { return nil }
        if let kind = PlacePlanner.kind(named: name), !name.contains(where: \.isNumber) { return .registered(kind) }
        // "퇴근길 안내해 줘": the spelling above makes "퇴근 길안내" of it
        if matches(name, "퇴근( ?길)?") { return .registered(.home) }
        if matches(name, "출근( ?길)?") { return .registered(.work) }
        if matches(name, "다음 ?(일정|스케줄)(의|이 있는)? ?(장소|주소|곳)?") { return .nextEntry }
        // The address has to be the whole destination: "세종대로 175", not "세종대로 175 옆 식당"
        if CalendarPlanner.address(in: name) == name { return .named(name) }
        let short = compact(name)
        guard (minPartLetters...maxNameLetters).contains(short.count), name.split(separator: " ").count <= maxNameWords,
              !unclear.contains(where: { name.contains($0) }), !vague.contains(short),
              // "그 식당", "3시까지", "엄마 집", "거래처 회사"
              !matches(name, "(그|이|저|그런|이런|저런|한|두|세|네) .*|.*\\d ?(시|분|층|호|번|번째|일|월|개)|.*(집|회사|사무실|직장|때|동안|거|것|데|쪽|곳)") else { return nil }
        let isPlace = placeEndings.contains { short.hasSuffix($0) && short != $0 }
        switch strength {
        case .route: return .named(name)
        // "서울역 안내해 줘": without "로", but it can only be a place
        case .guide: return marked || isPlace ? .named(name) : nil
        case .go: return isPlace ? .named(name) : nil
        }
    }

    /// "서울역까지" → "서울역". nil when "로" may belong to the name of a road ("세종대로 길 안내해 줘")
    private static func withoutParticle(_ words: String) -> (name: String, marked: Bool)? {
        let words = words.trimmingCharacters(in: .whitespaces)
        for particle in ["까지", "으로"] where words.hasSuffix(particle) {
            return (String(words.dropLast(particle.count)).trimmingCharacters(in: .whitespaces), true)
        }
        if words.hasSuffix("에"), PlacePlanner.kind(named: String(words.dropLast())) != nil || placeEndings.contains(where: { words.dropLast().hasSuffix($0) }) { return (String(words.dropLast()), true) }
        guard words.hasSuffix("로") else { return (words, false) }
        let stem = String(words.dropLast()).trimmingCharacters(in: .whitespaces)
        guard let last = stem.last else { return nil }
        if PlacePlanner.kind(named: stem) != nil || placeEndings.contains(where: { stem.hasSuffix($0) }) || last.isNumber || stem.hasSuffix("장소") || stem.hasSuffix("주소") {
            return (stem, true)
        }
        // "로" follows only a vowel or ㄹ; after any other letter it is part of the name ("테헤란로")
        guard takesRo(last) else { return (words, false) }
        return compact(stem).count >= minLettersForSlip && !"대도".contains(last) ? (stem, true) : nil
    }

    private static func takesRo(_ syllable: Character) -> Bool {
        guard let value = syllable.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(value) else { return true }
        let final = (value - 0xAC00) % 28
        return final == 0 || final == 8 // none, or ㄹ
    }

    private static let maxNameLetters = 25
    private static let maxNameWords = 4

    /// A reference, a condition, a second wish, or another app: Claude decides
    private static let unclear = ["거기", "여기", "저기", "그곳", "이곳", "아까", "방금", "다음", "이전", "처음", "마지막", "번째", "일정", "회의", "약속", "미팅", "근처", "가까운", "주변", " 앞", " 옆", " 뒤", "건너편", "맞은편",
                                  "맛집", "말고", "아니", "하지", "들렀", "들러", "들른", "거쳐", "경유", "그리고", "하고", "이랑", "내일", "모레", "오늘", "오전", "오후", "아침", "점심", "저녁",
                                  "새벽", "어디", "어떻게", "얼마", "뭐", "누구", "언제", "취소", "종료", "그만", "주소", "등록", "저장", "있는", "있던", "좋은", "싶은", "했던", "갔던", "가면",
                                  "가서", "하면", "먹고", "피해", "빠른", "유튜브", "클로드", "안경", "스피커", "블루투스", "이어폰", "소리", "음성", "목소리", "모드", "사진", "티맵", "네이버", "구글",
                                  "애플", "택시", "자전거", "오토바이", "킥보드", "에서 ", "설정", "화면", "메뉴", "기능", "사용", "방법", "천천히", "자세히", "간단", "영어", "한국어", "중국어", "일본어", "독일어", "카톡", "문자"]
    /// A kind of place, not a place: which one is meant depends on where the user is
    private static let vague: Set<String> = ["주유소", "충전소", "전기차충전소", "편의점", "약국", "병원", "은행", "카페", "커피숍", "식당", "마트", "화장실", "주차장", "호텔", "모텔", "시장", "공원",
                                             "학교", "역", "터미널", "공항", "휴게소", "세차장", "우체국", "경찰서", "소방서", "도서관", "백화점", "공장", "센터", "빌딩", "아파트", "안전하게", "홈", "앞", "뒤"]
    /// Names that end like this are places
    private static let placeEndings = ["역", "터미널", "공항", "병원", "의원", "마트", "시장", "초등학교", "중학교", "고등학교", "대학교", "공원", "호텔", "시청", "구청", "군청", "도청", "법원", "경찰서",
                                       "소방서", "우체국", "주민센터", "복지센터", "백화점", "휴게소", "도서관", "박물관", "미술관", "공장", "산업단지", "아파트", "빌딩", "타워"]
}

// MARK: - Answers

/// The app's own Korean answer about the calendar
enum CalendarSpeech {
    struct Entry: Equatable {
        let ref: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let place: String?
    }

    /// More would not be listened to
    static let maxEntries = 5

    static func answer(_ entries: [Entry], days: FreeCommand.Days, now: Date, calendar: Calendar) -> String {
        if days == .next {
            guard let next = next(entries, now: now) else { return "앞으로 일주일 안에는 일정이 없어요." }
            return next.start <= now && !next.allDay ? "지금 진행 중인 일정이 있어요. \(line(next, calendar, from: calendar.startOfDay(for: now)))."
                : "다음 일정이 있어요. \(day(max(next.start, calendar.startOfDay(for: now)), now: now, calendar: calendar)) \(line(next, calendar, from: calendar.startOfDay(for: now)))."
        }
        let name: String
        var severalDays = false
        var first = calendar.startOfDay(for: now)
        switch days {
        case .day(let offset):
            first = calendar.date(byAdding: .day, value: offset, to: first) ?? first
            name = day(first, now: now, calendar: calendar)
        case .span(let from, let to, let words):
            first = calendar.date(byAdding: .day, value: from, to: first) ?? first
            name = words
            severalDays = to > from
        case .next: name = ""
        }
        guard !entries.isEmpty else { return "\(name) 일정은 없어요. 방금 넣은 일정은 조금 뒤에 보일 수 있어요." }
        let told = entries.prefix(maxEntries).map { entry in
            (severalDays ? day(max(entry.start, first), now: now, calendar: calendar) + " " : "") + line(entry, calendar, from: first) + "."
        }
        let more = entries.count > maxEntries ? " 그 밖에 \(entries.count - maxEntries)건이 더 있어요." : ""
        return "\(name) 일정은 \(entries.count)건이에요. " + told.joined(separator: " ") + more
    }

    /// The next one to begin; otherwise the one that is running, otherwise one that lasts all day
    static func next(_ entries: [Entry], now: Date) -> Entry? {
        let open = entries.filter { $0.end > now }
        return open.first { !$0.allDay && $0.start > now } ?? open.first { !$0.allDay } ?? open.first
    }

    /// Where "다음 일정 장소로" leads. nil = not certain, Claude asks: the next entry has no single place, two begin at the
    /// same time, one that is running (late for it?) or one that lasts all day could be meant as well.
    static func destination(_ entries: [Entry], now: Date) -> Entry? {
        guard let next = next(entries, now: now), next.place != nil else { return nil }
        let rivals = entries.filter { $0.ref != next.ref && $0.end > now && ($0.start == next.start || ($0.start <= now && $0.place != nil)) }
        return rivals.isEmpty ? next : nil
    }

    /// `first`: beginning of the days asked for; an entry from the day before has no clock time of its own there
    private static func line(_ entry: Entry, _ calendar: Calendar, from first: Date) -> String {
        let when = entry.allDay ? "하루 종일" : (entry.start < first ? "전날부터 이어지는" : clock(entry.start, calendar))
        return "\(when) \(entry.title)" + (entry.place.map { ", 장소는 \($0)" } ?? "")
    }

    /// "오전 9시", "오후 3시 30분", "낮 12시", "0시 30분": "밤 12시 30분" would be taken for the end of the day
    static func clock(_ date: Date, _ calendar: Calendar) -> String {
        let hour = calendar.component(.hour, from: date), minute = calendar.component(.minute, from: date)
        return self.hour(hour) + (minute == 0 ? "" : " \(minute)분")
    }

    static func hour(_ hour: Int) -> String {
        guard hour > 0 else { return "0시" }
        return "\(hour < 12 ? "오전" : (hour == 12 ? "낮" : "오후")) \(hour % 12 == 0 ? 12 : hour % 12)시"
    }

    static func day(_ date: Date, now: Date, calendar: Calendar) -> String {
        let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        if (0...2).contains(distance) { return ["오늘", "내일", "모레"][distance] }
        let names = ["일", "월", "화", "수", "목", "금", "토"]
        return "\(calendar.component(.month, from: date))월 \(calendar.component(.day, from: date))일 \(names[calendar.component(.weekday, from: date) - 1])요일"
    }
}

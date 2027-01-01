import Foundation

/// The decisions behind the calendar functions, without EventKit – so the build can check them (Checks/Calendar).
enum CalendarPlanner {
    // MARK: Days and times

    /// Which days to read. No dates: today – with search words the next 90 days. The end is exclusive.
    struct Span: Equatable {
        let start: Date
        let end: Date
        /// The request was longer than `maxDays` and was cut
        var shortened = false
    }

    static let searchDays = 90
    static let maxDays = 366

    static func span(from: String?, to: String?, searching: Bool, now: Date, calendar: Calendar) -> Span? {
        let today = calendar.startOfDay(for: now)
        let start: Date
        if let from, !from.isEmpty {
            guard let day = day(from, calendar: calendar) else { return nil }
            start = day
        } else {
            start = today
        }
        let last: Date
        if let to, !to.isEmpty {
            guard let day = day(to, calendar: calendar), day >= start else { return nil }
            last = day
        } else if searching, from?.isEmpty ?? true {
            last = calendar.date(byAdding: .day, value: searchDays - 1, to: start) ?? start
        } else {
            last = start
        }
        guard let end = calendar.date(byAdding: .day, value: 1, to: last),
              let limit = calendar.date(byAdding: .day, value: maxDays, to: start) else { return nil }
        return Span(start: start, end: min(end, limit), shortened: end > limit)
    }

    /// "2026-12-24" → start of that day; nil for anything else, also for days that do not exist (2026-02-30)
    static func day(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2], (2000...2100).contains(year),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: date)
        guard back.year == year, back.month == month, back.day == day else { return nil }
        return calendar.startOfDay(for: date)
    }

    /// "15:00" → (15, 0)
    static func clock(_ text: String) -> (hour: Int, minute: Int)? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 2, let hour = parts[0], let minute = parts[1], (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    // MARK: A new entry

    struct NewEvent: Equatable {
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
    }

    enum Problem: Error, Equatable {
        case title, date, time, end, past
    }

    static let defaultMinutes = 60
    static let maxTitle = 200

    /// - Parameters:
    ///   - time: nil only together with `allDay`
    ///   - endDate: last day (inclusive) of an entry over several days
    static func newEvent(title: String?, date: String?, time: String?, allDay: Bool, minutes: Int?, endTime: String?, endDate: String?,
                         now: Date, calendar: Calendar) -> Result<NewEvent, Problem> {
        let title = (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return .failure(.title) }
        guard let first = date.flatMap({ day($0, calendar: calendar) }) else { return .failure(.date) }
        var last = first
        if let endDate, !endDate.isEmpty {
            guard let day = day(endDate, calendar: calendar), day >= first else { return .failure(.end) }
            last = day
        }
        if allDay {
            guard last >= calendar.startOfDay(for: now) else { return .failure(.past) }
            return .success(NewEvent(title: String(title.prefix(maxTitle)), start: first, end: last, allDay: true))
        }
        guard let clock = time.flatMap(clock),
              let start = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: first) else { return .failure(.time) }
        var end: Date?
        if let endTime, !endTime.isEmpty {
            guard let clock = Self.clock(endTime) else { return .failure(.end) }
            end = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: last)
            // "22:00 to 01:00" without an end day runs over midnight
            if let value = end, value <= start, last == first { end = calendar.date(byAdding: .day, value: 1, to: value) }
        } else if last > first {
            return .failure(.end)
        } else {
            let length = minutes.map { $0 > 0 ? $0 : defaultMinutes } ?? defaultMinutes
            end = calendar.date(byAdding: .minute, value: length, to: start)
        }
        guard let end, end > start else { return .failure(.end) }
        guard end > now else { return .failure(.past) }
        return .success(NewEvent(title: String(title.prefix(maxTitle)), start: start, end: end, allDay: false))
    }

    // MARK: Where a new entry is stored

    struct Book: Equatable {
        let id: String
        let title: String
        /// Name of the account in the iPhone settings ("Gmail", "iCloud", …)
        let account: String
        /// Account of the CalDAV kind (Google and iCloud both are)
        let isCalDAV: Bool
        let isDefault: Bool
    }

    /// Google first, because the user keeps the calendar there: the iPhone's default calendar when it is a Google one,
    /// else the main calendar of the Google account (named after the mail address), else any Google calendar, else the default.
    /// - Parameter books: only calendars that can be written to
    static func target(among books: [Book], named wish: String? = nil) -> Book? {
        if let wish = wish.map(compact), !wish.isEmpty,
           let hit = books.first(where: { compact($0.title) == wish }) ?? books.first(where: { compact($0.title).contains(wish) })
            ?? books.first(where: { compact($0.account).contains(wish) }) {
            return hit
        }
        let google = books.filter(isGoogle)
        return google.first { $0.isDefault }
            ?? google.first { $0.title.contains("@") }
            ?? google.first
            ?? books.first { $0.isDefault }
            ?? books.first
    }

    /// iOS calls the account "Gmail" unless the user renamed it; a company account often carries its mail address
    static func isGoogle(_ book: Book) -> Bool {
        guard book.isCalDAV else { return false }
        let account = book.account.lowercased()
        if account.contains("icloud") { return false }
        return ["gmail", "google", "구글", "지메일"].contains { account.contains($0) }
            || account.contains("@") || book.title.contains("@")
    }

    static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    // MARK: The place of an entry

    struct Place: Equatable {
        /// Street or lot address, ready for a geocoder
        var address: String?
        /// Name of the place, without the address
        var name: String?
    }

    /// Google writes "한국댓와일러, 대한민국 대구광역시 달서구 성서서로15길 26", Apple "name⏎address"; people write anything.
    /// nil: nothing to drive to (empty, or only a link to an online meeting).
    static func place(from location: String) -> Place? {
        let text = location
            // Example: https://meet.google.com/abc-defg-hij – https://regex101.com/?regex=(https%3F%3A%2F%2F%7Cwww%5C.)%5CS%2B
            .replacingOccurrences(of: "(https?://|www\\.)\\S+", with: " ", options: .regularExpression)
            // Example: (월암동), (우)42713 – https://regex101.com/?regex=%5C(%5B%5E)%5D*%5C)
            .replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression)
        let parts = text.components(separatedBy: CharacterSet(charactersIn: ",\n\r;|"))
            .map { clean($0) }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return nil }

        if let index = parts.firstIndex(where: { address(in: $0) != nil }), let address = address(in: parts[index]) {
            // A name may stand in the same part, before the address: "댓와일러 공장 대구 달서구 성서서로 15길 26"
            let before = parts[index].range(of: address).map { clean(String(parts[index][..<$0.lowerBound])) } ?? ""
            let name = before.isEmpty ? parts[..<index].first(where: { !isOnline($0) }) : before
            return Place(address: address, name: name)
        }
        let real = parts.filter { !isOnline($0) && !isCountry($0) && !isPostcode($0) }
        guard let first = real.first else { return nil }
        // Latin addresses ("26 Seongseoseo-ro 15-gil, Dalseo-gu, Daegu") only make sense as a whole
        // Regex example: https://regex101.com/?regex=%5Cd%2B.*-(ro%7Cgil%7Cdaero)%5Cb
        if text.range(of: "\\d+.*-(ro|gil|daero)\\b", options: [.regularExpression, .caseInsensitive]) != nil {
            return Place(address: parts.joined(separator: ", "), name: nil)
        }
        return Place(address: nil, name: first)
    }

    /// What follows a house number: never more digits, a floor, a room, a time, a date or an amount
    /// ("앞으로 2주", "예정대로 3월", "2동 301호", "010-1234" are no addresses)
    private static let notANumberOf = "(?!\\d|[-.:/]\\d|\\s?(층|호|시|분|명|주|월|일|년|개|회|차|건|원|인|%))"
    private static let regionToken = "[가-힣]{1,8}(특별자치시|특별자치도|특별시|광역시|시|도|구|군|읍|면)"
    /// "성서서로15길 26", "테헤란로 152", "강남대로 396-1" – not "세미나로 3시"
    private static let road = "[가-힣][가-힣0-9]*(대로|로|길)\\s?(\\d+(번)?길\\s?)?\\d+(-\\d+)?\(notANumberOf)"
    /// "월암동 123-4" – only together with a region, because "2동 301" is a room
    private static let lot = "[가-힣][가-힣0-9]*(동|리|가)\\s?(산\\s?)?\\d+(-\\d+)?\(notANumberOf)"
    private static let shortRegions = "서울|부산|대구|인천|광주|대전|울산|세종|경기|강원|충북|충남|전북|전남|경북|경남|제주"

    /// The address inside a text, from its first region word on; nil when there is none
    static func address(in text: String) -> String? {
        let regions = "((\(regionToken)|\(shortRegions))\\s+)"
        // Region words directly in front of the road or lot belong to the address
        // Examples: "대구광역시 달서구 성서서로15길 26", "대구 달서구 월암동 123-4", "경북 칠곡군 왜관읍 공단로 12"
        for pattern in ["\(regions){1,4}([가-힣0-9]+(동|읍|면|리)\\s+)?\(road)", "\(regions){1,4}\(lot)", road] {
            if let range = text.range(of: pattern, options: .regularExpression) { return clean(String(text[range])) }
        }
        return nil
    }

    // MARK: Where to drive for an entry

    enum Goal: Equatable {
        /// `source`: the field it was read from
        case place(Place, source: Source)
        /// Several different addresses in title and notes: the user has to say which one
        case several([String])
        case online
        case none
    }

    enum Source: String { case location, title, notes }

    /// The place field first. People also write the address into the title or the notes ("안전점검 대구 달서구 성서서로15길 26"):
    /// that counts when the place field is empty, online, or only names a room.
    static func goal(location: String?, title: String, notes: String?) -> Goal {
        let location = location ?? ""
        let field = place(from: location)
        if let field, field.address != nil || !isRoom(field.name ?? "") { return .place(field, source: .location) }

        for (text, source) in [(title, Source.title), (notes ?? "", Source.notes)] {
            let found = addresses(in: text)
            if found.count > 1 { return .several(found) }
            if let address = found.first {
                let name = field?.name ?? (source == .title ? clean(title.replacingOccurrences(of: address, with: " ")) : nil)
                return .place(Place(address: address, name: name.flatMap { $0.isEmpty ? nil : $0 }), source: source)
            }
        }
        if let field { return .place(field, source: .location) }
        return location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .none : .online
    }

    /// Notes can hold whole mails; an address further down is somebody's signature
    private static let maxSearched = 3_000

    /// Every different address in running text. Stricter than the place field: without a town in front only
    /// "성서서로15길 26" counts, because "앞으로 2" also ends in 로 and a number.
    static func addresses(in text: String) -> [String] {
        let plain = String(text.prefix(maxSearched))
            // Example: <br>, </a> – https://regex101.com/?regex=%3C%5B%5E%3E%5D%2B%3E
            .replacingOccurrences(of: "<[^>]+>", with: "\n", options: .regularExpression)
            // Example: https://naver.me/abc – https://regex101.com/?regex=(https%3F%3A%2F%2F%7Cwww%5C.)%5CS%2B
            .replacingOccurrences(of: "(https?://|www\\.)\\S+", with: " ", options: .regularExpression)
        var found: [String] = []
        for line in plain.components(separatedBy: .newlines) {
            var rest = Substring(line)
            while let range = firstAddress(in: rest) {
                let address = clean(String(rest[range]))
                // The same address once with and once without its town is one address
                if let index = found.firstIndex(where: { ends($0, with: address) || ends(address, with: $0) }) {
                    if address.count > found[index].count { found[index] = address }
                } else {
                    found.append(address)
                }
                rest = rest[range.upperBound...]
            }
        }
        return found
    }

    /// "대구 달서구 성서로 26" ends with "성서로 26" - "대구 남구 남성서로 26" does not
    private static func ends(_ long: String, with short: String) -> Bool {
        let words = long.split(separator: " "), wanted = compact(short)
        return words.indices.contains { compact(words[$0...].joined()) == wanted }
    }

    private static func firstAddress(in text: Substring) -> Range<Substring.Index>? {
        let regions = "((\(regionToken)|\(shortRegions))\\s+)"
        let side = "[가-힣][가-힣0-9]*(대로|로)\\s?\\d+(번)?길\\s?\\d+(-\\d+)?\(notANumberOf)"
        return ["\(regions){1,4}([가-힣0-9]+(동|읍|면|리)\\s+)?\(road)", "\(regions){1,4}\(lot)", side]
            .compactMap { text.range(of: $0, options: .regularExpression) }
            .min { ($0.lowerBound, $1.upperBound) < ($1.lowerBound, $0.upperBound) }
    }

    /// "2층 회의실", "A동 301호", "대강당": a room inside a building, nothing a map can find
    private static func isRoom(_ name: String) -> Bool {
        let text = name.lowercased()
        return ["회의실", "회의장", "강당", "교육장", "사무실", "세미나실", "휴게실", "meeting room", "conference room"].contains { text.contains($0) }
            // Example: 301호, 3층 – https://regex101.com/?regex=%5Cd%5Cs%3F(%EC%B8%B5%7C%ED%98%B8)
            || text.range(of: "\\d\\s?(층|호)", options: .regularExpression) != nil
    }

    private static func clean(_ text: String) -> String {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        while let first = words.first, isCountry(first) || isPostcode(first) { words.removeFirst() }
        while let last = words.last, isPostcode(last) { words.removeLast() }
        return words.joined(separator: " ")
    }

    private static func isCountry(_ text: String) -> Bool {
        ["대한민국", "southkorea", "republicofkorea", "korea"].contains(compact(text))
    }

    private static func isPostcode(_ text: String) -> Bool {
        text.count == 5 && text.allSatisfy { ("0"..."9").contains($0) }
    }

    private static let onlineWords = ["온라인", "화상회의", "화상", "비대면", "online", "microsoftteams회의", "microsoftteamsmeeting",
                                      "microsoftteams", "teams", "팀즈", "zoom", "줌", "googlemeet", "구글미트", "webex"]

    private static func isOnline(_ text: String) -> Bool { onlineWords.contains(compact(text)) }

    // MARK: Text for Claude

    /// Google writes "&#39;" and "&amp;" into notes: nobody wants to hear that
    private static func plain(_ text: String) -> String {
        let named = [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        var rest = Substring(named), out = ""
        // Example: "&#39;", "&#x27;" – https://regex101.com/?regex=%26%23(x%5B0-9a-f%5D%7B1%2C6%7D%7C%5Cd%7B1%2C7%7D)%3B
        while let range = rest.range(of: "&#(x[0-9a-f]{1,6}|\\d{1,7});", options: [.regularExpression, .caseInsensitive]) {
            let code = rest[range].dropFirst(2).dropLast()
            let value = code.first?.lowercased() == "x" ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
            out += rest[..<range.lowerBound] + (value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? " ")
            rest = rest[range.upperBound...]
        }
        return (out + rest).replacingOccurrences(of: "&amp;", with: "&")
    }

    /// One line, no line breaks, at most `limit` characters – notes of invitations can be pages long
    static func short(_ text: String?, limit: Int) -> String? {
        let words = plain((text ?? "")
            // Example: <br>, </a> – https://regex101.com/?regex=%3C%5B%5E%3E%5D%2B%3E
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !words.isEmpty else { return nil }
        return words.count > limit ? String(words.prefix(limit)) + "…" : words
    }

    // MARK: One entry in full

    /// More than this would take many minutes to read out
    static let maxFullNotes = 3_000
    static let maxNames = 20

    /// The whole notes with their lines, ready to be read out: no HTML, no Google Meet block, no web addresses
    static func fullNotes(_ text: String?, limit: Int = maxFullNotes) -> (text: String, cut: Bool)? {
        let all = plain((text ?? "")
            // Example: <br>, </p>, <li> – https://regex101.com/?regex=%3C(br%7C%2Fp%7C%2Fdiv%7Cli)%5B%5E%3E%5D*%3E
            .replacingOccurrences(of: "<(br|/p|/div|li)[^>]*>", with: "\n", options: [.regularExpression, .caseInsensitive])
            // Example: <b>, </a> – https://regex101.com/?regex=%3C%2F%3F%5Ba-z%5D%5B%5E%3E%5D*%3E
            .replacingOccurrences(of: "</?[a-z][^>]*>", with: " ", options: [.regularExpression, .caseInsensitive]))
            // Example: https://naver.me/abc – https://regex101.com/?regex=(https%3F%3A%2F%2F%7Cwww%5C.)%5CS%2B
            .replacingOccurrences(of: "(https?://|www\\.)\\S+", with: "(링크)", options: .regularExpression)
            .components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        // Google puts its own part between two lines of "-::~:~::~:~"; a single such line hides nothing
        let marks = all.filter { $0.hasPrefix("-::~") }.count
        var inMeetBlock = false
        let lines = all.filter { line in
            if line.hasPrefix("-::~") {
                inMeetBlock = !inMeetBlock && marks.isMultiple(of: 2)
                return false
            }
            return !inMeetBlock && !line.isEmpty
        }
        let whole = lines.joined(separator: "\n")
        guard !whole.isEmpty else { return nil }
        return whole.count > limit ? (String(whole.prefix(limit)) + "…", true) : (whole, false)
    }

    struct Guest {
        /// As the calendar gives it: often missing, or only the mail address
        let name: String?
        let answer: Answer
        let isOrganizer: Bool
        let isUser: Bool
        enum Answer: String { case coming, maybe, declined, open = "no answer yet" }
    }

    /// "4 besides the user: 김민수 (organizer, coming), 이영희 (no answer yet); 2 without a name". Mail addresses never go out.
    static func people(_ guests: [Guest]) -> String? {
        let others = guests.filter { !$0.isUser }
        guard !others.isEmpty else { return nil }
        let named = others.compactMap { guest -> String? in
            guard let name = guest.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty, !name.contains("@") else { return nil }
            return "\(name) (\(guest.isOrganizer ? "organizer, " : "")\(guest.answer.rawValue))"
        }
        var parts = [named.prefix(maxNames).joined(separator: ", ")].filter { !$0.isEmpty }
        if named.count > maxNames { parts.append("\(named.count - maxNames) more names") }
        if others.count > named.count { parts.append("\(others.count - named.count) without a name") }
        return "\(others.count) besides the user: " + parts.joined(separator: "; ")
    }

    private static let meetingSites: [(site: String, name: String)] = [
        ("meet.google.com", "Google Meet"), ("zoom.us", "Zoom"), ("teams.microsoft.com", "Teams"), ("teams.live.com", "Teams"), ("webex.com", "Webex"),
    ]

    /// The service of a link to an online meeting, wherever the entry carries it
    static func onlineMeeting(in texts: [String?]) -> String? {
        let text = texts.compactMap { $0 }.joined(separator: "\n").lowercased()
        return meetingSites.first { text.contains($0.site) }?.name
    }

    /// "Thu, Dec 24, 2026, 15:00–16:00", over several days with both days, or "all day"
    static func when(start: Date, end: Date, allDay: Bool, calendar: Calendar) -> String {
        let day = formatter("EEE, MMM d, yyyy", calendar)
        let time = formatter("HH:mm", calendar)
        if allDay {
            // Some accounts end an all-day entry at the next midnight
            let last = end > start ? end.addingTimeInterval(-1) : end
            return calendar.isDate(start, inSameDayAs: last) ? "\(day.string(from: start)), all day"
                : "\(day.string(from: start)) to \(day.string(from: last)), all day"
        }
        let to = calendar.isDate(start, inSameDayAs: end) ? time.string(from: end) : "\(day.string(from: end)), \(time.string(from: end))"
        return "\(day.string(from: start)), \(time.string(from: start))–\(to)"
    }

    private static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = format
        return f
    }

    // MARK: Saving only after a yes

    /// An entry may be saved only in a later turn than the one it was read out in: the user has to have answered in between.
    static func maySave(draftTurn: Int, currentTurn: Int, draftedAt: Date, now: Date) -> Bool {
        currentTurn > draftTurn && now.timeIntervalSince(draftedAt) < draftLifetime
    }

    static let draftLifetime: TimeInterval = 600

    // MARK: KakaoNavi key

    /// Kakao's native app key: 32 characters, 0-9 and a-f
    static func isKakaoKey(_ key: String) -> Bool {
        key.count == 32 && key.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    /// The app for a car route: KakaoNavi when it is named, or by itself once its key is entered
    static func opensNavi(named navigator: String?, key: String) -> Bool {
        navigator == "kakaonavi" || (navigator != "kakaomap" && isKakaoKey(key))
    }
}

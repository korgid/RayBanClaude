import Foundation

// Checks for the calendar functions: the real app code (CalendarPlanner.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

var seoul = Calendar(identifier: .gregorian)
if let zone = TimeZone(identifier: "Asia/Seoul") { seoul.timeZone = zone }

func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    seoul.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min)) ?? .distantPast
}

let now = at(2026, 12, 23, 13, 0)

do {
    print("Days to read")
    func span(_ from: String?, _ to: String?, _ search: Bool = false) -> CalendarPlanner.Span? {
        CalendarPlanner.span(from: from, to: to, searching: search, now: now, calendar: seoul)
    }
    check(span(nil, nil) == .init(start: at(2026, 12, 23), end: at(2026, 12, 24)), "nothing said: today")
    check(span("2026-12-24", nil) == .init(start: at(2026, 12, 24), end: at(2026, 12, 25)), "one day")
    check(span("2026-12-28", "2027-01-03") == .init(start: at(2026, 12, 28), end: at(2027, 1, 4)), "a week over the end of the year")
    check(span(nil, nil, true)?.end == at(2027, 3, 23), "searching: the next 90 days")
    check(span("2026-12-24", nil, true)?.end == at(2026, 12, 25), "searching on a named day stays on that day")
    check(span("2026-12-24", "2026-12-23") == nil, "end before start")
    check(span("내일", nil) == nil && span("2026-02-30", nil) == nil && span("2026-13-01", nil) == nil, "no real day")
    check(span("2020-01-01", "2026-12-31")?.shortened == true, "seven years are cut to one")
}

do {
    print("New entries")
    func make(_ title: String? = "회의", _ date: String? = "2026-12-24", _ time: String? = "15:00", allDay: Bool = false, minutes: Int? = nil,
              endTime: String? = nil, endDate: String? = nil) -> Result<CalendarPlanner.NewEvent, CalendarPlanner.Problem> {
        CalendarPlanner.newEvent(title: title, date: date, time: time, allDay: allDay, minutes: minutes, endTime: endTime, endDate: endDate,
                                 now: now, calendar: seoul)
    }
    func event(_ s: Date, _ e: Date, _ allDay: Bool = false) -> Result<CalendarPlanner.NewEvent, CalendarPlanner.Problem> {
        .success(.init(title: "회의", start: s, end: e, allDay: allDay))
    }
    check(make() == event(at(2026, 12, 24, 15), at(2026, 12, 24, 16)), "one hour unless told otherwise")
    check(make(minutes: 90) == event(at(2026, 12, 24, 15), at(2026, 12, 24, 16, 30)), "90 minutes")
    check(make(minutes: 0) == make() && make(minutes: -5) == make(), "useless length falls back to one hour")
    check(make(endTime: "17:30") == event(at(2026, 12, 24, 15), at(2026, 12, 24, 17, 30)), "end time")
    check(make(nil, endTime: "17:30") == .failure(.title) && make("  ") == .failure(.title), "title missing")
    check(make("회의", "2026-12-24", "22:00", endTime: "01:00") == event(at(2026, 12, 24, 22), at(2026, 12, 25, 1)), "over midnight")
    check(make("회의", nil) == .failure(.date) && make("회의", "2026-02-29") == .failure(.date), "date missing or impossible")
    check(make("회의", "2026-12-24", nil) == .failure(.time) && make("회의", "2026-12-24", "25:00") == .failure(.time), "time missing or impossible")
    check(make("회의", "2026-12-23", "03:00") == .failure(.past), "3 o'clock at night today is over (meant 15:00)")
    check(make("회의", "2026-12-23", "12:30") == event(at(2026, 12, 23, 12, 30), at(2026, 12, 23, 13, 30)), "already running is allowed")
    check(make("회의", "2026-12-25", nil, allDay: true) == event(at(2026, 12, 25), at(2026, 12, 25), true), "all day")
    check(make("회의", "2026-12-23", nil, allDay: true) == event(at(2026, 12, 23), at(2026, 12, 23), true), "all day today")
    check(make("회의", "2026-12-22", nil, allDay: true) == .failure(.past), "all day yesterday")
    check(make("회의", "2026-12-30", nil, allDay: true, endDate: "2027-01-02") == event(at(2026, 12, 30), at(2027, 1, 2), true), "several days")
    check(make("회의", "2026-12-24", "09:00", endTime: "18:00", endDate: "2026-12-26") == event(at(2026, 12, 24, 9), at(2026, 12, 26, 18)), "trip with times")
    check(make("회의", "2026-12-24", "09:00", endDate: "2026-12-26") == .failure(.end), "several days with a time need an end time")
    check(make(endDate: "2026-12-20") == .failure(.end), "ends before it starts")
}

do {
    print("Which calendar")
    typealias Book = CalendarPlanner.Book
    let icloud = Book(id: "1", title: "개인", account: "iCloud", isCalDAV: true, isDefault: true)
    let googleMain = Book(id: "2", title: "someone@gmail.com", account: "Gmail", isCalDAV: true, isDefault: false)
    let googleOther = Book(id: "3", title: "가족", account: "Gmail", isCalDAV: true, isDefault: false)
    let googleDefault = Book(id: "4", title: "업무", account: "Gmail", isCalDAV: true, isDefault: true)
    let renamed = Book(id: "5", title: "someone@company.com", account: "회사", isCalDAV: true, isDefault: false)
    let exchange = Book(id: "6", title: "일정", account: "someone@company.com", isCalDAV: false, isDefault: false)
    check(CalendarPlanner.target(among: [icloud, googleOther, googleMain])?.id == "2", "Google's main calendar, although iCloud is the default")
    check(CalendarPlanner.target(among: [googleMain, googleDefault])?.id == "4", "the default when it is a Google one")
    check(CalendarPlanner.target(among: [icloud, renamed])?.id == "5", "renamed Google account")
    check(CalendarPlanner.target(among: [exchange, icloud])?.id == "1", "no Google: the iPhone's default")
    check(CalendarPlanner.target(among: []) == nil, "no calendar at all")
    check(CalendarPlanner.target(among: [icloud, googleOther, googleMain], named: "가족")?.id == "3", "calendar named by the user")
    check(CalendarPlanner.target(among: [icloud, googleMain], named: "없는 달력")?.id == "2", "unknown name: the usual one")
}

do {
    print("Places")
    func place(_ text: String) -> CalendarPlanner.Place? { CalendarPlanner.place(from: text) }
    let road = "대구광역시 달서구 성서서로15길 26"
    check(place("한국댓와일러, 대한민국 \(road)") == .init(address: road, name: "한국댓와일러"), "Google: name, country and address")
    check(place("한국댓와일러\n\(road) (월암동)\n42713") == .init(address: road, name: "한국댓와일러"), "Apple: on several lines")
    check(place("댓와일러 공장 \(road)") == .init(address: road, name: "댓와일러 공장"), "name and address in one")
    check(place(road)?.address == road && place("42713 \(road)")?.address == road, "address alone, with postcode")
    check(place("대구 달서구 월암동 123-4")?.address == "대구 달서구 월암동 123-4", "lot address")
    check(place("서울특별시 강남구 테헤란로 152 강남파이낸스센터 5층")?.address == "서울특별시 강남구 테헤란로 152", "floor and building left out")
    check(place("경북 칠곡군 왜관읍 공단로 12")?.address == "경북 칠곡군 왜관읍 공단로 12", "town in a county")
    check(place("성서서로 15길 26")?.address == "성서서로 15길 26", "road without region")
    check(place("대구 달서구 달구벌대로 1130번길 7")?.address == "대구 달서구 달구벌대로 1130번길 7", "numbered side street")
    check(place("대구역") == .init(address: nil, name: "대구역"), "station: name only")
    check(place("회의실 2동 301호") == .init(address: nil, name: "회의실 2동 301호"), "a room is not an address")
    check(place("세미나로 3시까지")?.address == nil, "a time is not a house number")
    check(place("https://meet.google.com/abc-defg-hij") == nil && place("Microsoft Teams 회의") == nil && place("온라인") == nil && place("  ") == nil,
          "online or empty: nowhere to drive")
    check(place("Microsoft Teams 회의; 대구역")?.name == "대구역", "online and a room: the room")
    check(place("26 Seongseoseo-ro 15-gil, Dalseo-gu, Daegu, South Korea")?.address?.hasPrefix("26 Seongseoseo-ro") == true, "Latin address kept whole")
}

do {
    print("Where to drive for an entry")
    let road = "대구광역시 달서구 성서서로15길 26"
    func goal(_ location: String?, _ title: String = "안전점검 회의", _ notes: String? = nil) -> CalendarPlanner.Goal {
        CalendarPlanner.goal(location: location, title: title, notes: notes)
    }
    check(goal("한국댓와일러, \(road)") == .place(.init(address: road, name: "한국댓와일러"), source: .location), "the place field")
    check(goal("대구역", "회의", "문의: \(road)") == .place(.init(address: nil, name: "대구역"), source: .location), "a named place wins over an address in the notes")
    check(goal(nil, "안전점검 \(road)") == .place(.init(address: road, name: "안전점검"), source: .title), "address in the title")
    check(goal("", "회의", "장소: \(road)\n준비물: 안전화") == .place(.init(address: road, name: nil), source: .notes), "address in the notes")
    check(goal(nil, "회의", "<p>오시는 길<br>\(road)</p>") == .place(.init(address: road, name: nil), source: .notes), "notes with HTML")
    check(goal("2층 회의실", "회의", "\(road)으로 오세요.") == .place(.init(address: road, name: "2층 회의실"), source: .notes), "a room: the building is in the notes")
    check(goal("2층 회의실") == .place(.init(address: nil, name: "2층 회의실"), source: .location), "a room and nothing else")
    check(goal("온라인", "회의", road) == .place(.init(address: road, name: nil), source: .notes), "online field, address in the notes")
    check(goal("https://meet.google.com/abc") == .online && goal(nil) == .none && goal(" ", "대구 출장") == .none, "online, or nothing")
    check(goal(nil, "회의", "본사: \(road)\n공장: 경북 칠곡군 왜관읍 공단로 12") == .several([road, "경북 칠곡군 왜관읍 공단로 12"]), "two addresses: ask")
    check(goal(nil, "성서서로15길 26 방문", road) == .place(.init(address: "성서서로15길 26", name: "방문"), source: .title), "road and side street without a town")
    check(CalendarPlanner.addresses(in: "\(road)\n성서서로15길 26") == [road], "the same address twice is one")
    check(CalendarPlanner.addresses(in: "주소는 \(road). 전화 053-123-4567") == [road], "full stop after the address")
    for text in ["앞으로 2주 동안 진행", "예정대로 3월 5일", "내일도 앞으로 2주", "제주도 별도로 30명", "참석자 수시로 10분", "회의실 2동 301호", "3시 회의", "전화 010-1234-5678",
                 "예산 회의로 2026년 계획", "대구 수시로 3회"] {
        check(CalendarPlanner.addresses(in: text).isEmpty, "no address: \(text)")
    }
    let started = Date()
    _ = CalendarPlanner.addresses(in: String(repeating: "대구시 달서구 회의로 진행하고 앞으로 2주 ", count: 400))
    check(Date().timeIntervalSince(started) < 2, "long notes take no time")
}

do {
    print("The camera stays off for the calendar")
    for text in ["오늘 일정 읽어 줘", "내일 일정 보여 줘", "이번 주 스케줄 봐 줘", "다음 일정 장소로 안내해 줘"] { check(!VisionIntent.needsImage(text), text) }
    for text in ["이 일정표 읽어 줘", "이게 무슨 일정이야", "일정 적힌 종이 읽어 줘", "이거 뭐야", "저 간판 읽어 줘"] { check(VisionIntent.needsImage(text), text) }
}

do {
    print("One entry in full")
    let long = (1...40).map { "\($0). 화학물질 보관 장소의 표지를 확인하고 담당자를 정합니다." }.joined(separator: "\n")
    check(long.count > 1_000 && CalendarPlanner.fullNotes(long)! == (long, false), "long notes stay whole, with their lines")
    check(CalendarPlanner.fullNotes("<p>안건</p><ul><li>예산 &amp; 인원</li><li>점검</li></ul>")!.text == "안건\n예산 & 인원\n점검", "HTML becomes lines")
    check(CalendarPlanner.fullNotes("온도 <5도, 농도 >10%")!.text == "온도 <5도, 농도 >10%", "signs in the text stay")
    let meet = "준비물 가져오기\n\n-::~:~::~:~:~::-\nJoin with Google Meet: https://meet.google.com/abc-defg-hij\nPIN: 123\n-::~:~::~:~:~::-\n끝나고 정리"
    check(CalendarPlanner.fullNotes(meet)!.text == "준비물 가져오기\n끝나고 정리", "without Google's own block")
    check(CalendarPlanner.fullNotes("안건\n-::~:~::-\n끝나고 정리")!.text == "안건\n끝나고 정리", "a single mark hides nothing")
    check(CalendarPlanner.fullNotes("자료 https://naver.me/abc 참고")!.text == "자료 (링크) 참고", "no web address is read out")
    check(CalendarPlanner.fullNotes(" \n<br>") == nil && CalendarPlanner.fullNotes(nil) == nil, "no notes")
    let cut = CalendarPlanner.fullNotes(String(repeating: "가", count: 3_001))!
    check(cut.cut && cut.text.count == 3_001, "far too long: cut, and said so")
    check(CalendarPlanner.onlineMeeting(in: [nil, nil, meet]) == "Google Meet", "link inside Google's block is found")
    check(CalendarPlanner.onlineMeeting(in: ["https://us02web.zoom.us/j/1", nil]) == "Zoom" && CalendarPlanner.onlineMeeting(in: ["본사 회의실", nil]) == nil, "Zoom, and none")
    func guest(_ name: String?, _ answer: CalendarPlanner.Guest.Answer = .coming, organizer: Bool = false, user: Bool = false) -> CalendarPlanner.Guest {
        .init(name: name, answer: answer, isOrganizer: organizer, isUser: user)
    }
    check(CalendarPlanner.people([guest("김민수", organizer: true), guest("이영희", .open), guest("a@b.kr"), guest(nil), guest("나", user: true)])
          == "4 besides the user: 김민수 (organizer, coming), 이영희 (no answer yet); 2 without a name", "names, never mail addresses")
    check(CalendarPlanner.people([guest("a@b.kr")]) == "1 besides the user: 1 without a name", "only a mail address: a number")
    check(CalendarPlanner.people([guest("나", user: true)]) == nil && CalendarPlanner.people([]) == nil, "nobody else")
    check(CalendarPlanner.people((1...25).map { guest("직원\($0)") })!.hasSuffix("; 5 more names"), "a long list is shortened")
    for text in ["메모 전체 읽어 줘", "나머지도 읽어 줘", "두 번째 내용 보여 줘"] { check(VisionIntent.followsCalendar(text), "still the entry: \(text)") }
    for text in ["이거 읽어 줘", "설명서 읽어 줘", "간판 내용 읽어 줘", "저 메모지 읽어 줘"] { check(!VisionIntent.followsCalendar(text), "something in view: \(text)") }
}

do {
    print("Texts, confirmation and key")
    func when(_ s: Date, _ e: Date, _ allDay: Bool = false) -> String { CalendarPlanner.when(start: s, end: e, allDay: allDay, calendar: seoul) }
    check(when(at(2026, 12, 24, 15), at(2026, 12, 24, 16)) == "Thu, Dec 24, 2026, 15:00–16:00", "one hour")
    check(when(at(2026, 12, 24, 22), at(2026, 12, 25, 1)) == "Thu, Dec 24, 2026, 22:00–Fri, Dec 25, 2026, 01:00", "over midnight")
    check(when(at(2026, 12, 25), at(2026, 12, 26), true) == "Fri, Dec 25, 2026, all day", "all day, ending at midnight")
    check(when(at(2026, 12, 25), at(2026, 12, 25, 23, 59), true) == "Fri, Dec 25, 2026, all day", "all day, ending at 23:59")
    check(when(at(2026, 12, 25), at(2026, 12, 25), true) == "Fri, Dec 25, 2026, all day", "all day, start = end")
    check(CalendarPlanner.short("<b>안건</b>\n\n 예산", limit: 50) == "안건 예산" && CalendarPlanner.short(" \n", limit: 5) == nil, "notes on one line")
    check(CalendarPlanner.short("R&amp;D 회의 &#39;안건&#x27; A&nbsp;B", limit: 50) == "R&D 회의 '안건' A B", "HTML signs are not read out")
    check(CalendarPlanner.short("&amp;#39;", limit: 50) == "&#39;" && CalendarPlanner.short("&#99999999;&#1114112;", limit: 50) != nil, "odd signs do no harm")
    check(CalendarPlanner.short("가나다라마바", limit: 3) == "가나다…", "long notes are cut")
    func may(_ draft: Int, _ turn: Int, _ age: TimeInterval) -> Bool {
        CalendarPlanner.maySave(draftTurn: draft, currentTurn: turn, draftedAt: now, now: now.addingTimeInterval(age))
    }
    check(!may(4, 4, 1), "never saved in the turn it was read out in")
    check(may(4, 5, 20) && !may(4, 5, 700), "saved after an answer, not after ten minutes")
    check(CalendarPlanner.isKakaoKey("0123456789abcdef0123456789abcdef"), "Kakao key")
    check(!CalendarPlanner.isKakaoKey("") && !CalendarPlanner.isKakaoKey("0123456789abcdef0123456789abcdeg")
          && !CalendarPlanner.isKakaoKey("0123456789abcdef"), "not a Kakao key")
    let key = "0123456789abcdef0123456789abcdef"
    check(CalendarPlanner.opensNavi(named: nil, key: key), "with the key KakaoNavi without naming it")
    check(!CalendarPlanner.opensNavi(named: "kakaomap", key: key), "KakaoMap when it is named")
    check(!CalendarPlanner.opensNavi(named: nil, key: ""), "KakaoMap without a key")
    check(CalendarPlanner.opensNavi(named: "kakaonavi", key: ""), "KakaoNavi asked for without a key: the reason is told")
}

for text in ["안전보건표지 설치 기준 알려 줘", "산업안전보건법 표지 조항 보여 줘", "안녕하세요를 영어로 보여 줘", "오늘 뉴스 보여 줘"] {
    check(!VisionIntent.needsImage(text), "knowledge, no camera: \(text)")
}
for text in ["이거 영어로 뭐야?", "이 표지 기준에 맞아?", "이 서류 법에 맞는지 봐 줘", "저 간판 읽어 줘", "이거 뭐야?"] {
    check(VisionIntent.needsImage(text), "in view, a photo: \(text)")
}

for text in ["보이스피싱이 뭐야?", "토요일이거나 일요일에 갈까?", "시험 보는 날이 언제야", "사진 찍지 마", "이것저것 생각이 많아", "가 보는 게 좋을까", "읽지 말고 들어 줘", "재미있는 이야기 읽어 줘", "시를 하나 읽어 줘", "포장마차 추천해 줘", "카메라 추천해 줘", "이건 비밀인데", "손에 땀이 나", "눈앞이 깜깜해", "바코드가 뭐야", "사진 잘 찍는 법 알려 줘", "이거 말고 다른 얘기 해 줘", "이것 좀 기억해 줘", "회의 내용 보여 줘", "독서 기록 보여 줘", "기록 보여 줘", "이건 건너뛰자"] {
    check(!VisionIntent.needsImage(text), "only looks like a wish for a photo: \(text)")
}
for text in ["내가 보는 장면 알려 줘", "지금 보이는 거 설명해 줘", "이거 찍어 줘", "이거 읽어 줘", "이 꽃 이름이 뭐야", "저 건물 뭐야", "앞에 있는 거 뭐야", "여기 뭐라고 적혀 있어", "이 이야기 읽어 줘", "이 표시 읽어 줘", "이거 사진 찍어 줘", "이 회의록 서류 읽어 줘", "이거 기록 읽어 줘"] { check(VisionIntent.needsImage(text), "still a photo: \(text)") }

for text in ["날씨 알아봐 줘", "대구 맛집 찾아봐 줘", "물어봐 줘", "문자 읽어 줘", "지도 보여 줘", "피곤해 보여", "영화 보는 중이야", "사진관 위치", "화면 밝기 어떻게 줄여", "책 읽어야 하는데", "이거 하나만 더 물어볼게", "이 말 뭐야", "이 노래 뭐야", "역 앞에 뭐 있어"] { check(!VisionIntent.needsImage(text), "about something else: \(text)") }
for text in ["이 버튼 뭐야", "저 새 뭐야", "이 약 먹어도 돼", "이 기계 어떻게 써", "뭐라고 적혀 있어", "앞에 뭐 있어", "무슨 색이야", "이 기사 읽어 줘", "이것 좀 봐 줘", "옷 좀 봐 줘", "글씨 좀 읽어 줘"] { check(VisionIntent.needsImage(text), "one points at it: \(text)") }

print(failures == 0 ? "ALL CALENDAR CHECKS PASSED" : "\(failures) CALENDAR CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

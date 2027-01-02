import Foundation

// Checks for the commands that cost nothing: the real app code (FreeCommand.swift), run before every build.
// "free" = done by the app itself, "Claude" = not certain enough, the API is asked.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? Date()
}
let now = at(25, 14) // a Friday
let lists = ["좋아하는 연주곡", "운동할 때", "영어 회화 1", "영어 회화 2"]

func of(_ text: String) -> FreeCommand? { FreeCommand.of(text, playlists: lists, now: now, calendar: calendar) }
func free(_ command: FreeCommand, _ texts: String...) {
    texts.forEach { text in
        let got = of(text)
        check(got == command, "free: \(text)" + (got == command ? "" : " -> \(got.map { "\($0)" } ?? "Claude")"))
    }
}
func claude(_ texts: String...) {
    texts.forEach { text in
        let got = of(text)
        check(got == nil, "Claude: \(text)" + (got.map { " -> \($0)" } ?? ""))
    }
}

// Home and work
free(.route(.registered(.work), travel: nil, navigator: nil), "출근길 안내해 줘", "출근길 길 안내")
free(.route(.registered(.home), travel: nil, navigator: nil), "퇴근길 안내해 줘", "퇴근길 길 안내해 줘",
     "집으로 안내해 줘.", "집으로 가자", "집에 가자", "집 가자", "우리 집으로 길 안내해 줘", "집까지 길안내", "집으로 안네해조", "집으로 데려다 줘", "음 집으로 가 줘", "클로드야 집으로 안내해 주세요",
     "집 가는 길 알려 줘", "지금 집으로 출발", "집으로 길 좀 찾아 줘", "집까지 안내 부탁해", "이제 집에 갈래", "집으로 안내해 줄 수 있어?", "집으로 내비 켜 줘")
free(.route(.registered(.work), travel: nil, navigator: nil),
     "회사로 안내해 줘.", "회사로 가자", "회사까지 길 안내해 주세요", "사무실로 안내해줘", "회사 길 안내", "우리 회사로 가자", "회사 가는 길 안내해 줘", "빨리 회사로 가 줘")
free(.route(.registered(.work), travel: "walk", navigator: nil), "회사까지 걸어서 가는 길 안내해 줘", "걸어서 회사까지 길 안내해 줘", "도보로 회사 안내해 줘")
free(.route(.registered(.home), travel: "transit", navigator: nil), "버스로 집까지 길 안내해 줘", "집까지 대중교통 길 안내")
free(.clock, "지금 몇 시야", "몇 시예요?", "시간 알려 줘")
free(.date, "오늘 며칠이야", "오늘 무슨 요일이야?", "오늘 날짜 알려 줘")
free(.thanks, "고마워", "정말 고마워요", "수고했어")
free(.goodNight, "잘 자")
free(.costs, "이번 달 요금")
free(.route(.registered(.home), travel: nil, navigator: "kakaonavi"), "카카오내비로 집")
free(.route(.registered(.home), travel: nil, navigator: nil), "집으로 가는 길", "집 가는 길")
free(.route(.named("대구역"), travel: nil, navigator: nil), "대구역 가는 길")
free(.route(.registered(.home), travel: "car", navigator: nil), "차로 집까지 안내해 줘")
free(.route(.registered(.work), travel: nil, navigator: "kakaomap"), "카카오맵으로 회사 안내해 줘", "회사까지 카카오 맵으로 길 안내해 줘")
free(.route(.registered(.work), travel: nil, navigator: "kakaonavi"), "카카오내비로 회사 안내해 줘", "네비로 회사까지 안내해 줘")
// Places by name and address
free(.route(.named("서울역"), travel: nil, navigator: nil), "서울역까지 길 안내해 줘", "서울역으로 가자", "서울역 길 안내", "서울역으로 안내해 줘", "서울역 가는 길 알려줘", "서울역 안내해 줘", "서울역에 데려다줘")
free(.route(.named("롯데월드"), travel: nil, navigator: nil), "롯데월드까지 길 안내해 줘.", "롯데월드로 안내해 줘")
free(.route(.named("서울 종로구 세종대로 175"), travel: nil, navigator: nil), "서울 종로구 세종대로 175으로 안내해 줘", "서울 종로구 세종대로 175까지 길 안내해 줘", "서울 종로구 세종대로 175으로 가자")
free(.route(.named("이마트 성수점"), travel: nil, navigator: nil), "이마트 성수점까지 안내해 줘")
free(.route(.named("테헤란로"), travel: nil, navigator: nil), "테헤란로 길 안내해 줘")
free(.route(.named("세종대로"), travel: nil, navigator: nil), "세종대로로 안내해 줘", "세종대로까지 길 안내해 줘")
free(.route(.nextEntry, travel: nil, navigator: nil), "다음 일정 장소로 안내해 줘.", "다음 일정으로 가자", "다음 일정 주소로 길 안내해 줘", "다음 일정 장소까지 길 안내")
// Never guessed
claude("집에 가는 길", "돌아가는 길", "올라가는 길", "내가 가는 길", "성공으로 가는 길", "고마운데 다시 해 줘", "몇 시에 시작해", "오늘 며칠 남았어")
claude("자전거 타고 서울역까지 안내해 줘", "서울역에서 대구역까지 길 안내해 줘")
claude("거기로 안내해 줘", "여기로 가자", "두 번째로 안내해 줘", "아까 그 식당으로 가자", "그 병원으로 안내해 줘", "근처 주유소로 안내해 줘", "주유소로 가자", "편의점까지 길 안내해 줘", "가까운 약국 가는 길 알려 줘",
       "3시 회의 주소로 가자", "3시까지 회사로 가자", "내일 회사로 안내해 줘", "엄마 집으로 가자", "친구 집까지 안내해 줘", "거래처 회사로 안내해 줘", "집 앞 편의점으로 안내해 줘", "집 말고 회사로 가자",
       "마트 들렀다가 집으로 가자", "집으로 안내하지 마", "집으로 가지 말자", "길 안내해 줘", "안내해 줘", "가자", "안내 종료", "길 안내 그만", "세종대로 길 안내해 줘", "을지로 안내해 줘",
       "영어로 안내해 줘", "천천히 안내해 줘", "사용법 안내해 줘", "처음으로 가자", "다음 곡으로 가 줘", "앞으로 가 줘", "티맵으로 회사 안내해 줘", "택시로 집에 가자", "걸어서 버스로 집까지 안내해 줘",
       "오늘 집에 갈래", "집에 가고 싶어", "집에 가면 뭐 하지", "집까지 얼마나 걸려", "우리 집 주소는 서울 종로구 세종대로 175", "여기를 회사로 저장해 줘", "다음 회의 장소로 안내해 줘",
       "세종대로 175 옆 식당으로 안내해 줘", "여행 가자", "밥 먹으러 가자", "우리 같이 가자", "롯데월드 갔다가 집으로 안내해 줘")

// YouTube
free(.playlist("좋아하는 연주곡", shuffle: false), "유튜브 좋아하는 연주곡 재생목록 틀어 줘.", "좋아하는 연주곡 틀어 줘", "유튜브에서 좋아하는 연주곡 틀어줘", "유투브 좋아하는 연주곡을 재생해 줘", "좋아하는 연주국 틀어 줘", "연주곡 틀어 줘", "좋아하는 연주곡 듣자")
free(.playlist("좋아하는 연주곡", shuffle: true), "유튜브 좋아하는 연주곡 재생목록 섞어서 틀어 줘.", "좋아하는 연주곡 랜덤으로 틀어 줘", "좋아하는 연주곡 셔플 재생")
free(.playlist("영어 회화 2", shuffle: false), "영어 회화 2 틀어 줘")
free(.askPlaylist, "유튜브 틀어 줘", "유튜브", "유튜브 켜 줘", "재생목록 틀어 줘")
claude("영어 회화 틀어 줘", "영어 회화 3 틀어 줘", "좋아하는 연주곡 말고 다른 거 틀어 줘", "유튜브 아이유 노래 틀어 줘", "음악 틀어 줘", "노래 틀어 줘", "라디오 틀어 줘", "유튜브에서 소화기 점검 찾아 줘", "유튜브가 뭐야")
check(FreeCommand.playlistAnswer("좋아하는 연주곡이요", names: lists) == .playlist("좋아하는 연주곡", shuffle: false), "free: answer 좋아하는 연주곡이요")
check(FreeCommand.playlistAnswer("운동할 때로 섞어서 틀어 줘", names: lists) == .playlist("운동할 때", shuffle: true), "free: answer 운동할 때로 섞어서")
check(FreeCommand.playlistAnswer("집으로 가자", names: lists) == nil, "an answer that is no playlist")

// Calendar (25 December 2026 is a Friday)
free(.calendar(.day(0)), "오늘 일정 알려 줘", "오늘 일정 뭐야", "오늘 스케줄 좀 알려줘요", "오늘 일정 읽어 주세요", "오늘 뭐 있어?", "일정 알려 줘", "오늘 내 일정 어떻게 돼요", "25일 일정 알려 줘", "오늘 무슨 일정 있어?", "금요일 일정 알려 줘")
free(.calendar(.day(1)), "내일 일정 알려 줘", "내일 일정 있어?", "내일 뭐 있어요?", "내일 약속 있어?", "내일은 뭐 있어", "이번 주 토요일에 뭐 있어", "내일 약속 없어?", "토요일 일정 뭐야", "12월 26일 일정 말해 줘")
free(.calendar(.day(2)), "모레 일정 알려 줘", "내일모레 일정")
free(.calendar(.day(3)), "월요일 일정 알려 줘", "다음 주 월요일 일정 알려 줘", "28일 일정", "월요일에 약속 있어?", "월요일에 뭐 있어")
free(.calendar(.day(9)), "3일 일정 알려 줘")
free(.calendar(.span(from: 0, to: 2, name: "이번 주 남은")), "이번 주 일정 알려 줘")
free(.calendar(.span(from: 1, to: 2, name: "이번 주말")), "이번 주말 일정 뭐야", "주말 일정 알려 줘", "주말에 약속 있어?", "주말에 뭐 있어")
free(.calendar(.span(from: 8, to: 9, name: "다음 주말")), "다음 주말 일정 알려 줘")
free(.calendar(.day(-5)), "12월 20일 일정 알려 줘")
free(.calendar(.span(from: 3, to: 9, name: "다음 주")), "다음 주 일정 정리해 줘")
free(.calendar(.next), "다음 일정 뭐야", "다음 일정 언제야?", "다음 일정 알려 줘")
claude("오늘 일정 추가해 줘", "내일 3시에 회의 일정 넣어 줘", "오늘 일정 취소해 줘", "오늘 오후 일정 알려 줘", "다음 치과 언제야?", "오늘 일정 메모 전체 읽어 줘", "방금 넣은 일정 알려 줘", "오늘하고 내일 일정 알려 줘",
       "내일 몇 시에 뭐 있어?", "이 일정표 읽어 줘", "오늘 일정 카톡으로 보내 줘", "회의 일정 알려 줘", "내일 일정 주소 알려 줘", "일정", "31일에 뭐 하지", "내일 일정 비워 줘", "45일 일정 알려 줘")

// KakaoTalk
free(.sendMeetingSummary(today: false), "회의 요약 카톡으로 보내 줘", "회의 요약 카카오톡으로 보내줘", "지난 회의 요약을 카톡으로 보내 주세요", "카톡으로 회의 요약 보내 줘", "방금 회의 요약 카톡으로 전송해 줘")
free(.readMeetingSummary(today: false), "회의 요약 읽어 줘", "지난 회의 요약 들려 줘", "회의록 보여 줘", "마지막 회의 요약 다시 읽어 줘")
free(.readMeetingSummary(today: true), "오늘 회의 요약 알려 줘")
free(.sendMeetingSummary(today: true), "오늘 회의 요약 카톡으로 보내 줘")
claude("이거 카톡으로 보내 줘", "어제 회의 요약 카톡으로 보내 줘", "회의 요약 짧게 줄여서 카톡으로 보내 줘", "회의 요약 김 과장한테 카톡으로 보내 줘", "회의 내용 카톡으로 보내 줘")

// Everything else is no business of this file
claude("", "이거 뭐야?", "최근 사진 분석해 줘", "오늘 뉴스 알려 줘", "안경으로 듣기", "회의듣기 시작", "클로드랑 대화할래", "네", "산업안전보건법 제38조 알려 줘")

// What is said about the calendar
func entry(_ title: String, _ start: Date, hours: Int = 1, allDay: Bool = false, place: String? = nil) -> CalendarSpeech.Entry {
    CalendarSpeech.Entry(ref: title, title: title, start: start, end: start.addingTimeInterval(TimeInterval(hours * 3600)), allDay: allDay, place: place)
}
func says(_ entries: [CalendarSpeech.Entry], _ days: FreeCommand.Days, _ text: String) {
    let got = CalendarSpeech.answer(entries, days: days, now: now, calendar: calendar)
    check(got == text, "says: \(text)" + (got == text ? "" : " -> \(got)"))
}
let safety = entry("안전회의", at(25, 9), place: "2층 회의실"), audit = entry("점검", at(25, 15, 30), place: "수원공장"), dentist = entry("치과", at(26, 12))
says([safety, audit], .day(0), "오늘 일정은 2건이에요. 오전 9시 안전회의, 장소는 2층 회의실. 오후 3시 30분 점검, 장소는 수원공장.")
says([dentist], .day(1), "내일 일정은 1건이에요. 낮 12시 치과.")
says([], .day(3), "12월 28일 월요일 일정은 없어요. 방금 넣은 일정은 조금 뒤에 보일 수 있어요.")
says([audit, dentist], .span(from: 0, to: 2, name: "이번 주 남은"), "이번 주 남은 일정은 2건이에요. 오늘 오후 3시 30분 점검, 장소는 수원공장. 내일 낮 12시 치과.")
says([safety, audit, dentist], .next, "다음 일정이 있어요. 오늘 오후 3시 30분 점검, 장소는 수원공장.")
says([entry("교육", at(25, 13), hours: 2)], .next, "지금 진행 중인 일정이 있어요. 오후 1시 교육.")
says([entry("출장", at(24, 9), hours: 40)], .day(0), "오늘 일정은 1건이에요. 전날부터 이어지는 출장.")
says([safety], .next, "앞으로 일주일 안에는 일정이 없어요.")
says((9...15).map { entry("일 \($0)", at(26, $0)) }, .day(1), "내일 일정은 7건이에요. 오전 9시 일 9. 오전 10시 일 10. 오전 11시 일 11. 낮 12시 일 12. 오후 1시 일 13. 그 밖에 2건이 더 있어요.")
check(CalendarSpeech.destination([safety, audit, dentist], now: now)?.title == "점검", "next place: the one that is not over")
check(CalendarSpeech.destination([dentist], now: now) == nil, "next place: none without a place")
check(CalendarSpeech.destination([audit, entry("면접", at(25, 15, 30), place: "본관")], now: now) == nil, "next place: two at the same time are asked about")

let running = entry("교육", at(25, 13), hours: 2)
says([running, audit], .next, "다음 일정이 있어요. 오늘 오후 3시 30분 점검, 장소는 수원공장.")
check(CalendarSpeech.destination([running, audit], now: now)?.title == "점검", "next place: a running entry without a place does not matter")
check(CalendarSpeech.destination([entry("교육", at(25, 13), hours: 2, place: "본관"), audit], now: now) == nil, "next place: late for the running one? Claude asks")
check(CalendarSpeech.destination([entry("통화", at(25, 15)), audit], now: now) == nil, "next place: an entry without a place is not skipped silently")

print(failures == 0 ? "All checks of the free commands passed" : "\(failures) check(s) of the free commands FAILED")
exit(failures == 0 ? 0 : 1)

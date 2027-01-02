import Foundation

// Checks for what the Claude app saved in Reminders: the real app code (InboxPlanner.swift, FreeCommand.swift), run
// before every build. Names and addresses are made up.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
func at(_ day: Int, _ hour: Int = 0) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? Date() }
let now = at(25, 14)
typealias Item = InboxPlanner.Item
func item(_ title: String, _ notes: String? = nil, at created: Date = at(20), due: Date? = nil, time: Bool = false, done: Bool = false, own: Bool = true, field: String? = nil) -> Item {
    Item(id: title, title: title, notes: notes, location: field, created: created, due: due, dueHasTime: time, done: done, ownList: own)
}

// Reading a place out of what Claude writes
func place(_ item: Item, _ name: String?, _ address: String?) {
    let got = InboxPlanner.place(of: item)
    check(got?.name == name && got?.address == address, "place: \(item.title) / \(item.notes ?? "-")" + (got?.name == name && got?.address == address ? "" : " -> \(String(describing: got))"))
}
let long = "대구 달서구 성서서로15길 26"
place(item("한빛상사 주소", long), "한빛상사", long)
place(item("한빛상사", "주소: \(long)\n담당 김 과장 010-1234-5678"), "한빛상사", long)
place(item("한빛상사: \(long)"), "한빛상사", long)
place(item("한빛상사 - \(long)"), "한빛상사", long)
place(item("\(long) (한빛상사)"), "한빛상사", long)
place(item("거래처 한빛상사 주소", "세종대로 110"), "거래처 한빛상사", "세종대로 110")
place(item("한빛상사", "세종대로 110", own: false), nil, nil) // too little outside the app's own list
place(item("한빛상사 방문", long, own: false), "한빛상사 방문", long)
place(item("주소", long), long, long)
place(item("한빛상사", field: long), "한빛상사", long)
place(item("우유 사기"), nil, nil)
place(item("보고서 내기", "예정대로 3월까지"), nil, nil)
place(item("한빛상사", "본사 서울 중구 세종대로 110, 공장 \(long)"), nil, nil) // two addresses: asked about

// Which one is meant
let hanbit = item("한빛상사 주소", long, at: at(22)), green = item("그린텍 거래처", "서울 중구 세종대로 110", at: at(21)), mother = item("엄마 집", "경북 칠곡군 왜관읍 공단로 12", at: at(10))
let saved = InboxPlanner.places(in: [mother, hanbit, green, item("우유 사기")])
func of(_ text: String, _ saved: [InboxPlanner.Place] = saved) -> FreeCommand? { FreeCommand.of(text, playlists: ["좋아하는 연주곡"], saved: saved, now: now, calendar: calendar) }
func says(_ command: FreeCommand?, _ texts: String...) { says(command, saved, texts) }
func says(_ command: FreeCommand?, _ saved: [InboxPlanner.Place], _ texts: [String]) {
    texts.forEach { text in
        let got = of(text, saved)
        check(got == command, "\(command.map { "\($0)" } ?? "Claude"): \(text)" + (got == command ? "" : " -> \(got.map { "\($0)" } ?? "Claude")"))
    }
}
func route(_ item: Item, travel: String? = nil, navigator: String? = nil) -> FreeCommand { .route(.saved(item.id), travel: travel, navigator: navigator) }
says(route(hanbit), "한빛상사로 안내해 줘", "한빛상사로 길 안내해 줘.", "한빛상사까지 길안내", "한빛상사 가자", "한빛상사로 가자", "아까 말한 한빛상사로 안내해 줘", "한빛상사 주소로 안내해 줘",
     "클로드에서 저장한 한빛상사로 안내해 줘")
says(route(hanbit, travel: "walk"), "한빛상사까지 걸어서 길 안내해 줘")
says(route(hanbit, navigator: "kakaomap"), "카카오맵으로 한빛상사 길 안내해 줘")
says(route(mother), "엄마 집으로 가자", "엄마 집으로 안내해 줘")
says(route(green), "아까 그 거래처로 안내해 줘", "그 거래처로 가자", "그린텍으로 안내해 줘")
says(.route(.registered(.home), travel: nil, navigator: nil), "집으로 가자")
says(.route(.registered(.work), travel: nil, navigator: nil), "회사로 가자")
says(.route(.named("서울역"), travel: nil, navigator: nil), "서울역까지 길 안내해 줘")
says(nil, "거기로 안내해 줘", "한빛상사 말고 그린텍으로 안내해 줘", "한빛상사 옆 식당으로 안내해 줘", "아까 그 식당으로 안내해 줘", "방금 저장한 곳으로 안내해 줘", "한빛상사 들렀다가 집으로 가자")

let today = InboxPlanner.places(in: [mother, item("새봄산업", long, at: at(25, 13))])
says(route(item("새봄산업")), today, ["방금 저장한 곳으로 안내해 줘", "아까 저장한 주소로 안내해 줘", "아까 그 거래처로 안내해 줘", "방금 클로드에 말한 주소로 가자"])
let two = InboxPlanner.places(in: [item("새봄산업", long, at: at(25, 13)), item("가온테크", "서울 중구 세종대로 110", at: at(25, 12))])
says(route(item("새봄산업")), two, ["방금 저장한 곳으로 안내해 줘"])
says(nil, two, ["아까 그 거래처로 안내해 줘", "아까 저장한 곳으로 안내해 줘"])
let alike = InboxPlanner.places(in: [item("한빛상사 본사", long), item("한빛상사 공장", "서울 중구 세종대로 110")])
says(route(item("한빛상사 공장")), alike, ["한빛상사 공장으로 안내해 줘"])
check(InboxPlanner.find("한빛상사", in: alike, now: now) == nil, "two that begin alike: not guessed")
check(InboxPlanner.find("한빛산사", in: saved, now: now) == nil, "only sounds alike: not guessed")
let near = InboxPlanner.places(in: [item("대구역 앞 상가", long), item("수원공장", "서울 중구 세종대로 110"), item("한빛상사 본사", "경북 칠곡군 왜관읍 공단로 12")])
says(.route(.named("대구역"), travel: nil, navigator: nil), near, ["대구역으로 안내해 줘"])
says(.route(.named("수원"), travel: nil, navigator: nil), near, ["수원까지 길 안내해 줘"])
says(route(item("한빛상사 본사")), near, ["한빛상사로 안내해 줘"])
let moved = InboxPlanner.places(in: [item("한빛상사", "서울 중구 세종대로 110", at: at(1)), item("한빛상사", long, at: at(24))])
check(moved.count == 1 && moved[0].address == long, "saved again: the newest address counts")
check(InboxPlanner.places(in: [item("한빛상사", long, done: true)]).count == 1, "ticked off: still known")

// Asking
says(.savedAddress(hanbit.id), "한빛상사 주소 알려 줘", "한빛상사 주소가 뭐야?")
says(.savedPlaces, "저장한 주소 알려 줘", "클로드에서 저장한 주소 뭐 있어?", "안경 앱에 저장된 주소 알려 줘")
says(.tasks, "할 일 알려 줘", "할 일 뭐 있어?", "내 할일 읽어 줘", "남은 할 일 알려 줘", "미리 알림 읽어 줘", "미리 알림에 있는 할 일 알려 줘")
says(.calendar(.day(0)), "오늘 일정 알려 줘")
says(nil, "주소 알려 줘", "없는상사 주소 알려 줘", "오늘 할 일 알려 줘")

func told(_ items: [Item], _ text: String) {
    let got = InboxPlanner.tellTasks(items, now: now, calendar: calendar)
    check(got == text, "says: \(text)" + (got == text ? "" : " -> \(got)"))
}
told([], "미리 알림에 남은 할 일이 없어요.")
told([hanbit, item("우유 사기"), item("보고서 내기", due: at(26, 15), time: true), item("서류", due: at(25)), item("전화", due: at(24)), item("끝난 일", done: true)],
     "할 일은 4건이에요. 기한이 지난 12월 24일 목요일 전화. 오늘 서류. 내일 오후 3시 보고서 내기. 우유 사기.")
told([item("거래처 방문, \(long)", due: at(25))], "할 일은 1건이에요. 오늘 거래처 방문, \(long).")
told([item("택배 보내기 \(long)", own: false)], "할 일은 1건이에요. 택배 보내기 \(long).")
check(InboxPlanner.tellPlaces(saved) == "저장된 주소는 3곳이에요. 한빛상사, 그린텍 거래처, 엄마 집.", "says the saved places")
let list = InboxPlanner.listing([hanbit, item("우유 사기"), item("남의 목록 일", own: false)], places: InboxPlanner.places(in: [hanbit]))
check(list.contains("[s1] 한빛상사 | address: \(long)") && list.contains("- 우유 사기") && !list.contains("남의"), "for Claude: refs, own notes, nothing from other lists")

print(failures == 0 ? "All checks of the inbox passed" : "\(failures) check(s) of the inbox FAILED")
exit(failures == 0 ? 0 : 1)

import Foundation

// Checks for home, work and "around here": the real app code (PlacePlanner.swift), run before every build.
// All addresses are public buildings, never the user's own.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

typealias P = PlacePlanner
var seoul = Calendar(identifier: .gregorian)
seoul.timeZone = TimeZone(identifier: "Asia/Seoul")!
func at(_ day: Int, _ hour: Int) -> Date { seoul.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }
let thursdayNoon = at(24, 12), thursdayNight = at(24, 21), saturdayNoon = at(26, 12)

let cityHall = P.Point(latitude: 35.8714, longitude: 128.6014) // Daegu city hall
let dalseo = P.Point(latitude: 35.8299, longitude: 128.5327)   // Dalseo district office
let gangnam = P.Point(latitude: 37.4979, longitude: 127.0276)
let home = P.Place(address: "대구 중구 공평로 88", area: "대구광역시 중구 동인동", point: cityHall)
let work = P.Place(address: "대구 달서구 학산로 45", area: "대구광역시 달서구 월성동", point: dalseo)
let both: [P.Kind: P.Place] = [.home: home, .work: work]

do {
    print("Which area")
    func base(_ places: [P.Kind: P.Place], _ here: P.Point?, _ date: Date) -> P.Base {
        P.base(places: places, here: here, hereArea: here == gangnam ? "서울특별시 강남구" : nil, date: date, calendar: seoul)
    }
    check(base(both, cityHall, thursdayNoon) == .near(.home), "at home during working hours: home")
    check(base(both, dalseo, thursdayNight) == .near(.work), "at work at night: work")
    check(base(both, gangnam, thursdayNoon) == .away("서울특별시 강남구"), "in Seoul: ask")
    check(base(both, nil, thursdayNoon) == .byTime(.work), "no position, weekday noon: work")
    check(base(both, nil, thursdayNight) == .byTime(.home) && base(both, nil, saturdayNoon) == .byTime(.home), "no position, evening or weekend: home")
    check(base(both, nil, at(24, 8)) == .byTime(.work) && base(both, nil, at(24, 18)) == .byTime(.home), "limits of the working hours")
    check(base([.home: home], nil, thursdayNoon) == .byTime(.home) && base([.work: work], nil, saturdayNoon) == .byTime(.work), "only one registered")
    check(base([.home: home], gangnam, thursdayNoon) == .away("서울특별시 강남구"), "only home registered, far away: ask")
    check(base([:], nil, thursdayNoon) == .unknown && base([:], gangnam, thursdayNoon) == .hereOnly("서울특별시 강남구"), "nothing registered")
}

do {
    print("Text for Claude")
    func block(_ base: P.Base, _ places: [P.Kind: P.Place] = both) -> String { P.promptBlock(places: places, base: base) }
    let all = [P.Base.near(.home), .byTime(.work), .away("서울특별시 강남구"), .away(nil), .hereOnly(nil), .unknown].map { block($0) }
    check(all.allSatisfy { !$0.contains("공평로") && !$0.contains("학산로") && !$0.contains("35.") }, "never the street, the number or the position")
    check(block(.near(.work)).contains("Use 대구광역시 달서구 월성동"), "area of the base")
    check(block(.away("서울특별시 강남구")).contains("ask first"), "far away: ask first")
    check(block(.unknown, [:]).contains("Home: not registered"), "nothing registered")
}

do {
    print("Area words")
    check(P.area(found: ["대구광역시", "달서구", "월성동"], address: "대구 달서구 학산로 45") == "대구광역시 달서구 월성동", "geocoder words win")
    check(P.area(found: ["대구광역시", "대구광역시", nil, "월성동"], address: "대구 달서구 학산로 45") == "대구광역시 달서구 월성동", "missing district from the address")
    check(P.area(found: ["경상북도", "칠곡군", "왜관읍"], address: "") == "경상북도 칠곡군 왜관읍", "town")
    check(P.area(found: ["경기도", "성남시", "분당구", "정자동"], address: "경기 성남시 분당구 불정로 6") == "경기도 성남시 분당구 정자동", "city with districts")
    check(P.area(found: [], address: "대구시 중구 공평로 88 101동 1203호") == "대구시 중구", "the building number is not a neighbourhood")
    check(P.area(found: ["서울특별시", "종로구", "종로3가"], address: "") == "서울특별시 종로구 종로3가", "종로3가")
    check(P.area(found: ["경기도", "광주시"], address: "") == "경기도 광주시", "광주시 in 경기 is a city")
    check(P.isRegion("서울 강남구") && P.isRegion("대구") && !P.isRegion("수성못") && !P.isRegion("대구 수성못") && !P.isRegion(" "), "a region or a landmark")
    check(P.district(of: "대구 달서구 학산로 45") == "대구 달서구" && P.district(of: "경북 구미시 송정대로 55") == "경북 구미시", "district of an address")
    check(P.district(of: "공평로 88") == nil && P.district(of: "대구 공평로 88") == nil, "no district said")
    check(P.agrees(address: "대구 달서구 학산로 45", area: "대구광역시 달서구 월성동"), "same place")
    check(!P.agrees(address: "대구 중구 공평로 88", area: "서울특별시 중구 태평로1가"), "대구 found in 서울")
    check(!P.agrees(address: "대구 중구 공평로 88", area: "대구광역시 달서구 월성동"), "another district")
    check(P.agrees(address: "경북 구미시 송정대로 55", area: "경상북도 구미시 송정동") && P.agrees(address: "공평로 88", area: "대구광역시 중구"), "short names, no region said")
}

do {
    print("Names and distances")
    check(P.kind(named: "우리 집") == .home && P.kind(named: "회사") == .work && P.kind(named: "Home") == .home, "home and work by name")
    check(P.kind(named: "집밥 식당") == nil && P.kind(named: "한국회사") == nil && P.kind(named: "") == nil, "not every name with 집")
    let km = P.distanceKm(cityHall, gangnam)
    check((225...250).contains(km), "Daegu – Seoul is about 237 km (\(Int(km)))")
    check(P.distanceText(0.352) == "350 m" && P.distanceText(1.24) == "1.2 km" && P.distanceText(0.998) == "1.0 km" && P.distanceText(0) == "10 m", "distance in words")
    func hit(_ name: String, _ latitude: Double) -> P.Hit { P.Hit(name: name, detail: "", point: P.Point(latitude: latitude, longitude: cityHall.longitude)) }
    let found = P.nearest([hit("C", 35.89), hit("A", 35.872), hit("A", 35.872), hit("Seoul", 37.5), hit("B", 35.875)], to: cityHall, withinKm: 3)
    check(found.map(\.hit.name) == ["A", "B", "C"], "nearest first, each once, nothing far away")
    check(P.nearest((0..<30).map { hit("\($0)", 35.8714 + Double($0) / 10000) }, to: cityHall, withinKm: 3).count == P.maxHits, "at most \(P.maxHits)")
    check(P.clean("  대구 중구\n공평로  88 ") == "대구 중구 공평로 88" && P.clean(String(repeating: "가", count: 500)).count == P.maxAddress, "one line, limited length")
}

do { // what the map found is only driven to when it is the place that was asked for
    for (found, asked) in [("세븐일레븐", "세븐일레븐"), ("한국댓와일러(주)", "한국댓와일러"), ("댓와일러", "한국댓와일러")] { check(P.samePlace(found, asked), "the same place: \(found) for \(asked)") }
    for (found, asked) in [("스타벅스 성서점", "스타벅스"), ("왜관읍", "왜관읍 공장"), ("세븐", "세븐일레븐 편의점"), ("", "집")] { check(!P.samePlace(found, asked), "another place: \(found) for \(asked)") }
}

print(failures == 0 ? "ALL PLACE CHECKS PASSED" : "\(failures) PLACE CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

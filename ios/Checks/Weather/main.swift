import Foundation

// Checks for the weather without the API: the real app code (WeatherPlanner.swift), run before every build.
// With two files as arguments it reads real answers of Open-Meteo (forecast, air) and tells them.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 14)) ?? Date() // a Friday

func of(_ text: String) -> FreeCommand? { FreeCommand.of(text, playlists: ["좋아하는 연주곡"], now: now, calendar: calendar) }
func free(_ topic: WeatherQuestion.Topic, _ area: WeatherQuestion.Area, _ days: FreeCommand.Days, _ texts: String...) {
    let wanted = FreeCommand.weather(WeatherQuestion(topic: topic, area: area, days: days))
    texts.forEach { text in
        let got = of(text)
        check(got == wanted, "free: \(text)" + (got == wanted ? "" : " -> \(got.map { "\($0)" } ?? "Claude")"))
    }
}

if CommandLine.arguments.count == 3 {
    let decoder = JSONDecoder()
    guard let forecast = FileManager.default.contents(atPath: CommandLine.arguments[1]), let air = FileManager.default.contents(atPath: CommandLine.arguments[2]) else {
        print("The files could not be read")
        exit(1)
    }
    do {
        let report = try decoder.decode(WeatherReport.self, from: forecast), dust = try decoder.decode(AirReport.self, from: air)
        let today = Date()
        for text in ["오늘 날씨 어때", "내일 비 와?", "지금 몇 도야", "이번 주 날씨", "미세먼지 어때", "내일 미세먼지 어때"] {
            guard case .weather(let question)? = FreeCommand.of(text, playlists: [], now: today, calendar: calendar) else { exit(1) }
            let answer = question.topic == .dust ? WeatherSpeech.dust(question, area: "서울", air: dust, hour: WeatherSpeech.hour(of: report), now: today, calendar: calendar)
                : WeatherSpeech.answer(question, area: "서울", report: report, now: today, calendar: calendar)
            check(answer != nil, "real data, \(text): \(answer ?? "-")")
        }
        check(report.daily.time.count == WeatherReport.days && report.hourly.temperature.count == WeatherReport.days * 24, "real data: all days are there")
        print(WeatherSpeech.forClaude(area: "서울", report: report, air: dust))
    } catch {
        check(false, "real data: \(error)")
    }
    exit(failures == 0 ? 0 : 1)
}

free(.general, .usual, .day(0), "오늘 날씨 어때?", "날씨 알려 줘", "날씨", "지금 날씨 어때요", "오늘 날씨", "오늘 날씨 좀 알려 주세요", "오늘은 날씨 어때", "일기예보 알려 줘")
free(.general, .usual, .day(1), "내일 날씨 어때", "내일 날씨는 어떨까?", "토요일 날씨 알려 줘")
free(.general, .usual, .span(from: 1, to: 2, name: "이번 주말"), "주말 날씨 어때", "이번 주말 날씨")
free(.general, .usual, .span(from: 0, to: 2, name: "이번 주 남은"), "이번 주 날씨 알려 줘")
free(.general, .usual, .span(from: 3, to: 9, name: "다음 주"), "다음 주 날씨 어때")
free(.general, .registered(.work), .day(0), "회사 날씨 어때", "회사 근처 날씨 알려 줘", "오늘 회사 쪽 날씨")
free(.general, .registered(.home), .day(1), "내일 집 날씨 어때", "내일 우리 집 근처 날씨")
free(.general, .here, .day(0), "여기 날씨 어때", "이 근처 날씨")
free(.general, .named("부산"), .day(1), "내일 부산 날씨 어때?", "부산 내일 날씨")
free(.general, .named("구미시"), .day(0), "구미 날씨 알려 줘", "구미시 날씨")
free(.general, .named("대구 중구"), .day(0), "대구 중구 날씨 알려 줘")
free(.rain, .usual, .day(0), "비 와?", "오늘 비 와요?", "오늘 비 올까?", "우산 챙겨야 돼?", "우산 필요해?", "오늘 비 소식 있어?", "오늘 눈 와?", "비 언제 와?", "밖에 비 와?", "지금 밖에 비 와", "우산 챙겨?", "지금 비 오고 있어?", "밖에 눈 내리고 있어")
free(.temperature, .usual, .day(0), "체감 온도 알려 줘", "체감온도 몇 도야")
free(.dust, .usual, .day(0), "초미세먼지 수치 알려 줘", "미세먼지 상태 어때")
free(.rainEnd, .usual, .day(0), "비 언제 그쳐?", "오늘 비 그칠까?", "비 그쳐?", "비 그쳤어?")
free(.rain, .usual, .day(1), "내일 비 와?", "내일 우산 가져가야 해?", "내일은 비 오나요")
free(.rain, .named("서울"), .day(1), "내일 서울에 비 와?")
free(.temperature, .usual, .day(0), "지금 몇 도야?", "오늘 추워?", "오늘 기온 알려 줘", "밖에 추워?", "오늘 많이 추워?", "오늘 최고 기온 몇 도야", "영하야?")
free(.general, .named("하남시"), .day(0), "하남 날씨")
free(.general, .named("칠곡군"), .day(0), "칠곡 날씨 알려 줘")
free(.temperature, .usual, .day(1), "내일 추울까?", "내일 기온 몇 도야")
free(.dust, .usual, .day(0), "미세먼지 어때?", "오늘 미세먼지 심해?", "초미세먼지 농도 알려 줘", "공기 어때")
free(.dust, .usual, .day(1), "내일 미세먼지 어때")
for text in ["거기 날씨 어때", "파리 날씨 어때", "오늘 오후에 비 와?", "비 오면 뭐 하지", "어제 날씨 어땠어", "날씨 때문에 회의가 취소됐어", "다음 달 날씨 어때", "출장 가는 곳 날씨 알려 줘", "내일 회식 때 비 와?",
             "소화기 안 온도 몇 도야", "작업장 온도 몇 도야", "서울하고 부산 날씨 알려 줘", "다음 주 미세먼지 어때", "보일러 온도 어때", "오늘 날씨 카톡으로 보내 줘", "이 음식 추워?", "손님이 와?"] {
    let got = of(text)
    check(got == nil, "Claude: \(text)" + (got.map { " -> \($0)" } ?? ""))
}

// What is told
func list(_ value: Double, rain: [Int: Double] = [:]) -> [Double?] { (0..<(WeatherReport.days * 24)).map { rain[$0] ?? value } }
func report(chance: [Int: Double] = [:], amount: [Int: Double] = [:], snow: [Int: Double] = [:], code: Int = 0) -> WeatherReport {
    WeatherReport(current: .init(time: "2026-12-25T14:15", temperature: 3.4, feels: -1.2, code: code),
                  hourly: .init(temperature: list(3), chance: list(10, rain: chance), amount: list(0, rain: amount), snow: list(0, rain: snow), code: list(0).map { $0.map { Int($0) } }),
                  daily: .init(time: (0..<WeatherReport.days).map { "2026-12-\(25 + $0)" }, code: Array(repeating: code, count: WeatherReport.days),
                               high: Array(repeating: 7.4, count: WeatherReport.days), low: Array(repeating: -2.3, count: WeatherReport.days), chance: Array(repeating: 10, count: WeatherReport.days)))
}
func says(_ text: String, _ data: WeatherReport, _ wanted: String) {
    guard case .weather(let question)? = of(text) else { return check(false, "understood: \(text)") }
    let got = WeatherSpeech.answer(question, area: "대구 중구", report: data, now: now, calendar: calendar)
    check(got == wanted, "says: \(wanted)" + (got == wanted ? "" : " -> \(got ?? "nil")"))
}
says("오늘 날씨 어때", report(), "지금 대구 중구의 기온은 3도이고 맑아요. 오늘은 최저 영하 2도, 최고 7도예요. 비나 눈 소식은 없어요. 확률은 가장 높을 때 10%예요.")
says("오늘 비 와?", report(chance: [17: 70]), "오늘 대구 중구에는 오후 5시쯤부터 비가 올 수 있어요. 확률은 가장 높을 때 70%예요. 우산을 챙기세요.")
says("오늘 비 와?", report(chance: [9: 90]), "오늘 대구 중구에는 비나 눈 소식은 없어요. 확률은 가장 높을 때 10%예요.")
says("오늘 비 와?", report(amount: [14: 1]), "오늘 대구 중구에는 지금부터 비가 올 수 있어요. 확률은 가장 높을 때 10%예요. 우산을 챙기세요.")
says("지금 비 오고 있어?", report(amount: [14: 1], code: 61), "오늘 대구 중구에는 지금 비가 오고 있어요. 우산을 챙기세요.")
says("밖에 눈 내리고 있어", report(code: 73), "오늘 대구 중구에는 지금 눈이 오고 있어요. 길이 미끄러울 수 있어요.")
says("내일 비 와?", report(chance: [24 + 18: 70], amount: [24 + 18: 0.4, 24 + 21: 1], snow: [24 + 21: 1]), "내일 대구 중구에는 오후 6시쯤부터 비나 눈이 올 수 있어요. 확률은 가장 높을 때 70%예요. 우산을 챙기고 미끄러운 길을 조심하세요.")
says("내일 눈 와?", report(chance: [24 + 6: 60], snow: [24 + 6: 1]), "내일 대구 중구에는 오전 6시쯤부터 눈이 올 수 있어요. 확률은 가장 높을 때 60%예요. 길이 미끄러울 수 있어요.")
says("지금 몇 도야", report(), "지금 대구 중구의 기온은 3도, 체감은 영하 1도예요. 오늘은 최저 영하 2도, 최고 7도예요.")
says("내일 날씨 어때", report(code: 3), "내일 대구 중구의 날씨는 흐림, 최저 영하 2도, 최고 7도예요. 비나 눈 소식은 없어요. 확률은 가장 높을 때 10%예요.")
says("주말 날씨", report(), "대구 중구의 이번 주말 날씨예요. 내일 맑음, 영하 2도에서 7도. 모레 맑음, 영하 2도에서 7도.")
let hazy = AirReport(hourly: .init(coarse: Array(repeating: 85.2, count: 96), fine: Array(repeating: 20, count: 96)))
let dust = WeatherSpeech.dust(WeatherQuestion(topic: .dust, area: .usual, days: .day(0)), area: "대구 중구", air: hazy, hour: 14, now: now, calendar: calendar)
check(dust == "지금 대구 중구의 미세먼지는 나쁨, 초미세먼지는 보통 수준이에요. 농도는 85, 20이고, 측정소 값이 아니라 예보 계산값이에요.", "dust: \(dust ?? "nil")")
let weekend = WeatherSpeech.dust(WeatherQuestion(topic: .dust, area: .usual, days: .span(from: 1, to: 2, name: "이번 주말")), area: "대구 중구", air: hazy, hour: 14, now: now, calendar: calendar)
check(weekend == "대구 중구의 예보예요. 내일 미세먼지 나쁨, 초미세먼지 보통. 모레 미세먼지 나쁨, 초미세먼지 보통. 측정소 값이 아니라 예보 계산값이에요.", "dust of the weekend: \(weekend ?? "nil")")
says("내일 비 와?", report(chance: [24: 70]), "내일 대구 중구에는 0시쯤부터 비가 올 수 있어요. 확률은 가장 높을 때 70%예요. 우산을 챙기세요.")
let told = WeatherSpeech.forClaude(area: "대구 중구", report: report(), air: hazy)
check(told.contains("Now: 3 C") && told.contains("PM10 85 나쁨") && told.count < 2_500, "for Claude: \(told.count) letters")
let gaps = Data("{\"current\":{\"time\":\"2026-12-25T14:15\",\"temperature_2m\":1,\"apparent_temperature\":null,\"weather_code\":0},\"hourly\":{\"temperature_2m\":[null],\"precipitation_probability\":[null],\"precipitation\":[null],\"snowfall\":[null],\"weather_code\":[null]},\"daily\":{\"time\":[\"2026-12-25\"],\"weather_code\":[null],\"temperature_2m_max\":[null],\"temperature_2m_min\":[null],\"precipitation_probability_max\":[null]}}".utf8)
let holes = try? JSONDecoder().decode(WeatherReport.self, from: gaps)
check(holes != nil && holes.flatMap { WeatherSpeech.answer(WeatherQuestion(topic: .general, area: .usual, days: .day(0)), area: "대구", report: $0, now: now, calendar: calendar) } == nil, "values missing: no invented answer")

let asked = WeatherQuestion(topic: .rain, area: .usual, days: .day(1))
for (text, name) in [("대구", "대구"), ("대구요", "대구"), ("대구 달서구로 봐 줘", "대구 달서구"), ("서울 강남구 날씨 알려 줘", "서울 강남구"), ("구미", "구미시")] {
    check(asked.answered(by: text) == WeatherQuestion(topic: .rain, area: .named(name), days: .day(1)), "the area asked for: \(text) -> \(asked.answered(by: text).map { "\($0)" } ?? "nil")")
}
check(asked.answered(by: "집") == WeatherQuestion(topic: .rain, area: .registered(.home), days: .day(1)) && asked.answered(by: "여기") == WeatherQuestion(topic: .rain, area: .here, days: .day(1)), "home and here as the area")
for text in ["아니야", "됐어", "유튜브 틀어 줘", "산업안전보건법 알려 줘", ""] { check(asked.answered(by: text) == nil, "no area: \(text)") }

print("What the API has cost")
for text in ["이번 달 요금 얼마야", "API 요금 얼마 썼어", "오늘 요금 얼마 나왔어?", "요금 알려 줘", "이번 달 비용 알려 줘"] { check(of(text) == .costs, "free: \(text)") }
for text in ["전기 요금 얼마야", "택시 요금 얼마야", "요금", "주차 비용 알려 줘"] { check(of(text) == nil, "Claude: \(text)") }

print(failures == 0 ? "All checks of the weather passed" : "\(failures) check(s) of the weather FAILED")
exit(failures == 0 ? 0 : 1)

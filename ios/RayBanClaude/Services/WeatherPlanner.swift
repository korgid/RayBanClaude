import Foundation

/// Weather without the Claude API: what was asked, what the forecast says, and how it is told. Judgement only, checked
/// before every build (Checks/Weather). The data comes from Open-Meteo (CC BY 4.0, free for private use, no key).
struct WeatherQuestion: Equatable {
    enum Topic: Equatable { case general, rain, temperature, dust
        /// "비 언제 그쳐?"
        case rainEnd
    }

    enum Area: Equatable {
        /// None named: where the user is, otherwise home or work by the time of day
        case usual
        case here
        case registered(PlacePlanner.Kind)
        case named(String)
    }

    let topic: Topic
    let area: Area
    let days: FreeCommand.Days

    /// The forecast gets vague after this
    static let maxDay = 9
    /// The air model looks only this far ahead
    static let maxDustDay = 3

    private static let polite = "(요|나요|까요|죠|지|니)?"
    private static let tell = "(좀 ?)?(알려 ?줘|말해 ?줘|얘기해 ?줘|들려 ?줘|확인해 ?줘|보여 ?줘|어때|어떨까|어떻게 ?돼|어떤가|뭐야|괜찮아|좋아)?"
    /// The end of the sentence says what is asked; the more special wish first
    private static let topics: [(topic: Topic, pattern: String)] = [
        (.dust, "(초미세 ?먼지|미세 ?먼지|공기 ?질|공기)(가|는|은|를|을)? ?((농도|수치|지수|상태)(가|는|은|를|을)? ?)?(\(tell)|많아|심해|나빠|없어)\(polite)$"),
        (.rainEnd, "(비|눈)(가|는|은)? ?(언제 ?|몇 ?시에 ?)?(그쳤어|그쳤나|그쳐|그칠까|그치|그치려나|그친대|멈춰|멈출까)\(polite)$"),
        (.rain, "(비|눈)(가|는|은|이)? ?(소식 ?|예보 ?)?(언제(부터|쯤)? ?|몇 ?시(에|부터)? ?)?(많이 ?)?(와|온다|오고 ?있어|내리고 ?있어|오나|올까|온대|오니|오려나|내려|내릴까|있어|올 ?것 ?같아)\(polite)$"),
        (.rain, "우산(이|을|은)? ?(필요해|필요할까|챙겨야 ?(돼|해|할까)|가져가야 ?(돼|해|할까)|들고 ?가야 ?(돼|해|할까)|챙길까|가져갈까|챙겨|챙겨 ?갈까|가져가|들고 ?갈까|써야 ?(돼|해))\(polite)$"),
        (.temperature, "((최고|최저|체감|바깥|현재) ?)?(기온|온도)(이|은|가|는|를|을)? ?(몇 ?도야|\(tell))\(polite)$"),
        (.temperature, "(몇 ?도야|몇 ?도|추워|추울까|춥|더워|더울까|덥|쌀쌀해|영하야|영하로 ?(내려가|떨어져))\(polite)$"),
        (.general, "(날씨|일기 ?예보)(가|는|은|를|을)? ?\(tell)\(polite)$"),
    ]
    private static let dayWords = "(^|\\s)(오늘|내일 ?모레|내일|모레|글피|이번 ?주말|주말|(이번 ?주|다음 ?주) ?([월화수목금토일]요일)?|[월화수목금토일]요일)(은|는|에|엔|에는|의|도)?(?=\\s|$)"

    /// nil = not understood as a whole: Claude is asked, and gets the same forecast by a tool
    static func of(_ text: String, now: Date, calendar: Calendar) -> WeatherQuestion? {
        guard let hit = topics.lazy.compactMap({ entry in text.range(of: "(^|\\s)" + entry.pattern, options: .regularExpression).map { (entry.topic, $0) } }).first else { return nil }
        var rest = String(text[..<hit.1.lowerBound]).trimmingCharacters(in: .whitespaces)
        var days = FreeCommand.Days.day(0)
        if let word = FreeCommand.take(dayWords, from: &rest) {
            let plain = word.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "(은|는|에|엔|에는|의|도)$", with: "", options: .regularExpression)
            guard let found = FreeCommand.offsets(of: plain == "주말" ? "이번주말" : plain, now: now, calendar: calendar) else { return nil }
            days = found
        }
        // "밖에 비 와?", "오늘 많이 추워?": nothing that changes what is asked
        _ = FreeCommand.take("(^|\\s)(지금 )?(밖에|밖은|바깥에|바깥은|밖에는|많이|꽤|혹시|좀)(?=\\s|$)", from: &rest)
        let last: Int
        switch days {
        case .day(let day): last = day
        case .span(let from, let to, _): last = max(from, to)
        case .next: return nil
        }
        guard last <= (hit.0 == .dust ? maxDustDay : maxDay + 4), !(days == .day(last) && last < 0) else { return nil }
        guard let area = area(rest) else { return nil }
        return WeatherQuestion(topic: hit.0, area: area, days: days)
    }

    /// "대구", "달서구로 봐 줘" after "어느 지역 날씨를 볼까요?": what was asked before, now with its area
    func answered(by text: String) -> WeatherQuestion? {
        // Example: "대구 달서구로 봐 줘" – https://regex101.com/?regex=(%EC%9D%B4%EC%9A%94%7C%EC%9A%94%7C%EC%9C%BC%EB%A1%9C%7C%EB%A1%9C)%3F%24
        let name = text.trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
            .replacingOccurrences(of: " ?(날씨|지역)?(를|을)? ?(로|으로)? ?((봐|보여|알려|찾아|말해) ?(줘요|줘|주세요))?$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(이요|요|이에요|예요)$", with: "", options: .regularExpression)
        guard !name.isEmpty, let area = Self.area(name), area != .usual else { return nil }
        return WeatherQuestion(topic: topic, area: area, days: days)
    }

    /// Cities people name without "시"; the others have to be named in full
    private static let cities: Set<String> = [
        "수원", "성남", "용인", "고양", "안양", "안산", "부천", "평택", "화성", "의정부", "파주", "김포", "시흥", "군포", "이천", "안성", "여주", "춘천", "원주", "강릉", "속초", "동해", "삼척", "태백",
        "남양주", "하남", "오산", "광명", "구리", "과천", "의왕", "양주", "포천", "동두천", "계룡",
        "청주", "충주", "제천", "천안", "아산", "공주", "보령", "서산", "당진", "논산", "전주", "군산", "익산", "정읍", "남원", "김제", "목포", "여수", "순천", "나주", "광양",
        "포항", "경주", "김천", "안동", "구미", "영주", "영천", "상주", "문경", "경산", "창원", "진주", "통영", "사천", "김해", "밀양", "거제", "양산", "서귀포",
    ]

    /// The same for counties. Left out: names that are everyday words or cities, too ("장수", "고성", "진도")
    private static let counties: Set<String> = [
        "칠곡", "성주", "고령", "청도", "군위", "의성", "청송", "영양", "영덕", "봉화", "예천", "울진", "울릉", "가평", "양평", "연천", "홍천", "횡성", "영월", "평창", "정선", "철원", "화천", "양구", "인제", "양양",
        "보은", "옥천", "진천", "괴산", "음성", "단양", "증평", "금산", "부여", "서천", "청양", "홍성", "태안", "완주", "무주", "임실", "순창", "고창", "부안", "담양", "곡성", "구례", "고흥", "보성", "화순", "장흥", "강진", "해남",
        "영암", "무안", "함평", "영광", "장성", "완도", "신안", "의령", "함안", "창녕", "남해", "하동", "산청", "함양", "거창", "합천",
    ]

    private static let townLevel = 3

    private static func area(_ words: String) -> Area? {
        let name = words.replacingOccurrences(of: "\\s*(지역|근처|주변|쪽|날씨)?(은|는|에|엔|에는|의|에서)?$", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return words.isEmpty ? .usual : (words.contains("근처") || words.contains("주변") ? .here : nil) }
        if let kind = PlacePlanner.kind(named: name) { return .registered(kind) }
        if ["여기", "이", "지금 있는 곳", "현재 위치", "지금 위치"].contains(name) { return .here }
        let full = name.split(separator: " ").map { cities.contains(String($0)) ? $0 + "시" : counties.contains(String($0)) ? $0 + "군" : String($0) }.joined(separator: " ")
        // With a city, a district or a town: "파리" also ends like a Korean village
        return PlacePlanner.isRegion(full) && full.split(separator: " ").contains { (PlacePlanner.level(of: String($0)) ?? .max) <= townLevel } ? .named(full) : nil
    }
}

/// The part of Open-Meteo's answer this app uses. Times are local (Asia/Seoul), the first day is today.
struct WeatherReport: Decodable, Equatable {
    struct Current: Decodable, Equatable {
        let time: String
        let temperature: Double
        let feels: Double?
        let code: Int
        enum CodingKeys: String, CodingKey { case time, temperature = "temperature_2m", feels = "apparent_temperature", code = "weather_code" }
    }

    struct Hourly: Decodable, Equatable {
        let temperature: [Double?]
        let chance: [Double?]
        let amount: [Double?]
        let snow: [Double?]
        let code: [Int?]
        enum CodingKeys: String, CodingKey {
            case temperature = "temperature_2m", chance = "precipitation_probability", amount = "precipitation", snow = "snowfall", code = "weather_code"
        }
    }

    struct Daily: Decodable, Equatable {
        let time: [String]
        let code: [Int?]
        let high: [Double?]
        let low: [Double?]
        let chance: [Double?]
        enum CodingKeys: String, CodingKey {
            case time, code = "weather_code", high = "temperature_2m_max", low = "temperature_2m_min", chance = "precipitation_probability_max"
        }
    }

    let current: Current
    let hourly: Hourly
    let daily: Daily

    static let days = 14
    static let query = [
        "timezone": "Asia/Seoul", "forecast_days": "\(days)", "wind_speed_unit": "ms",
        "current": "temperature_2m,apparent_temperature,weather_code",
        "hourly": "temperature_2m,precipitation_probability,precipitation,snowfall,weather_code",
        "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
    ]
}

/// Air model (CAMS): micrograms per cubic metre
struct AirReport: Decodable, Equatable {
    struct Hourly: Decodable, Equatable {
        let coarse: [Double?]
        let fine: [Double?]
        enum CodingKeys: String, CodingKey { case coarse = "pm10", fine = "pm2_5" }
    }

    let hourly: Hourly

    static let query = ["timezone": "Asia/Seoul", "forecast_days": "\(WeatherQuestion.maxDustDay + 1)", "hourly": "pm10,pm2_5"]
}

enum WeatherSpeech {
    private static let hoursPerDay = 24
    /// From this chance on rain is expected
    private static let likely = 50.0
    /// Millimetres an hour that count even when the chance is given as low
    private static let wet = 0.3

    // MARK: Words

    /// WMO weather codes as Open-Meteo documents them
    static func sky(_ code: Int) -> (noun: String, verb: String) {
        switch code {
        case 0: return ("맑음", "맑아요")
        case 1: return ("대체로 맑음", "대체로 맑아요")
        case 2: return ("구름 조금", "구름이 조금 있어요")
        case 3: return ("흐림", "흐려요")
        case 45, 48: return ("안개", "안개가 껴요")
        case 51...57: return ("이슬비", "이슬비가 와요")
        case 61...67: return ("비", "비가 와요")
        case 71...77: return ("눈", "눈이 와요")
        case 80...82: return ("소나기", "소나기가 와요")
        case 85, 86: return ("소낙눈", "소낙눈이 와요")
        case 95...99: return ("천둥번개", "천둥번개가 쳐요")
        default: return ("흐림", "흐려요")
        }
    }

    static func degrees(_ value: Double) -> String {
        let whole = Int(value.rounded())
        return whole < 0 ? "영하 \(-whole)도" : "\(whole)도"
    }

    /// Korean grades of the Ministry of Environment (24 hours)
    static func grade(coarse: Double) -> String { coarse <= 30 ? "좋음" : (coarse <= 80 ? "보통" : (coarse <= 150 ? "나쁨" : "매우 나쁨")) }
    static func grade(fine: Double) -> String { fine <= 15 ? "좋음" : (fine <= 35 ? "보통" : (fine <= 75 ? "나쁨" : "매우 나쁨")) }

    private static func hour(_ hour: Int) -> String {
        CalendarSpeech.hour(hour)
    }

    /// Example: "2026-12-26T06:15" → 6 – https://regex101.com/?regex=T(%5Cd%7B2%7D)
    private static func hourNow(_ report: WeatherReport) -> Int {
        report.current.time.range(of: "T\\d{2}", options: .regularExpression).flatMap { Int(report.current.time[$0].dropFirst()) } ?? 0
    }

    // MARK: Rain

    struct Rain: Equatable {
        /// First hour with rain or snow, nil = none expected
        let from: Int?
        let snow: Bool
        /// It begins as rain, and snow follows on the same day (or the other way round)
        let mixed: Bool
        /// Highest chance of the hours looked at
        let chance: Int
    }

    /// Rain or snow on a day; today only from this hour on
    static func rain(_ report: WeatherReport, day: Int) -> Rain {
        let start = day * hoursPerDay + (day == 0 ? hourNow(report) : 0)
        let hours = (start..<((day + 1) * hoursPerDay)).filter { report.hourly.chance.indices.contains($0) }
        func value(_ list: [Double?], _ index: Int) -> Double { list.indices.contains(index) ? list[index] ?? 0 : 0 }
        // It rains at this moment: "비나 눈 소식은 없어요" behind "비가 와요" when the hour was given a low chance
        let now = day == 0 && isWet(report.current.code) ? hours.first : nil
        let first = now ?? hours.first { value(report.hourly.chance, $0) >= likely || value(report.hourly.amount, $0) >= wet }
        let snowsFirst = now != nil ? (71...77).contains(report.current.code) || (85...86).contains(report.current.code) : first.map { value(report.hourly.snow, $0) > 0 } ?? false
        // Per hour: snowfall, or something wet without snowfall
        let kinds = Set(hours.filter { value(report.hourly.amount, $0) > 0 || value(report.hourly.snow, $0) > 0 }.map { value(report.hourly.snow, $0) > 0 })
        return Rain(from: first.map { $0 % hoursPerDay }, snow: snowsFirst, mixed: kinds.contains(!snowsFirst),
                    chance: Int(hours.map { value(report.hourly.chance, $0) }.max() ?? 0))
    }

    private static func isWet(_ code: Int) -> Bool { (51...99).contains(code) }

    /// "비 언제 그쳐?" was answered with "비가 올 수 있어요"
    private static func endSentence(_ report: WeatherReport, day: Int) -> String {
        guard let from = rain(report, day: day).from else { return day == 0 ? "지금은 비나 눈이 오지 않고, 남은 시간에도 소식이 없어요." : "비나 눈 소식은 없어요." }
        let begin = day * hoursPerDay + from
        func wetHour(_ index: Int) -> Bool {
            (report.hourly.chance.indices.contains(index) ? report.hourly.chance[index] ?? 0 : 0) >= likely || (report.hourly.amount.indices.contains(index) ? report.hourly.amount[index] ?? 0 : 0) >= wet
        }
        let what = rain(report, day: day).snow ? "눈" : "비"
        let isNow = day == 0 && from == hourNow(report)
        let start = isNow ? "" : "\(hour(from))쯤부터 \(what)\(what == "비" ? "가" : "이") 왔다가 "
        // The first of two dry hours: a single one is only a pause
        guard let end = (begin + 1..<min(begin + 2 * hoursPerDay, report.hourly.chance.count)).first(where: { !wetHour($0) && !wetHour($0 + 1) }) else {
            return "\(start)이틀 안에는 그친다는 예보가 없어요."
        }
        let when = end / hoursPerDay == day ? "" : (end / hoursPerDay == day + 1 ? "다음 날 " : "이틀 뒤 ")
        return start + "\(when)\(hour(end % hoursPerDay))쯤 그칠 것 같아요."
    }

    /// Codes of snow (open-meteo.com/en/docs): falling, grains, showers
    private static func isSnow(_ code: Int) -> Bool { (71...77).contains(code) || (85...86).contains(code) }

    /// - Parameter sky: the weather code of this moment
    private static func rainSentence(_ rain: Rain, day: Int, now: Int, sky: Int) -> String {
        // "지금 비 오고 있어?" was answered with "지금부터 비가 올 수 있어요", or even "비나 눈 소식은 없어요"
        if day == 0, isWet(sky) {
            return isSnow(sky) ? "지금 눈이 오고 있어요. 길이 미끄러울 수 있어요." : "지금 비가 오고 있어요. 우산을 챙기세요."
        }
        guard let from = rain.from else { return "비나 눈 소식은 없어요. 확률은 가장 높을 때 \(rain.chance)%예요." }
        let what = rain.mixed ? "비나 눈이" : rain.snow ? "눈이" : "비가"
        let when = day == 0 && from == now ? "지금부터" : "\(hour(from))쯤부터"
        return "\(when) \(what) 올 수 있어요. 확률은 가장 높을 때 \(rain.chance)%예요. \(rain.mixed ? "우산을 챙기고 미끄러운 길을 조심하세요." : rain.snow ? "길이 미끄러울 수 있어요." : "우산을 챙기세요.")"
    }

    // MARK: Answers

    /// nil = the data does not reach that far
    static func answer(_ question: WeatherQuestion, area: String, report: WeatherReport, now: Date, calendar: Calendar) -> String? {
        switch question.days {
        case .next: return nil
        case .span(let from, let to, let name):
            let days = (max(0, from)...max(0, from, to)).filter { report.daily.time.indices.contains($0) }
            guard !days.isEmpty else { return nil }
            let lines = days.compactMap { line(report, day: $0, now: now, calendar: calendar) }
            return lines.isEmpty ? nil : "\(area)의 \(name) 날씨예요. " + lines.joined(separator: " ")
        case .day(let day):
            guard report.daily.time.indices.contains(day), let low = at(report.daily.low, day), let high = at(report.daily.high, day), let code = at(report.daily.code, day) else { return nil }
            let rain = rain(report, day: day)
            let date = name(of: day, now: now, calendar: calendar)
            let current = report.current
            let range = "최저 \(degrees(low)), 최고 \(degrees(high))"
            switch question.topic {
            case .rain:
                return "\(date) \(area)에는 " + rainSentence(rain, day: day, now: hourNow(report), sky: current.code)
            case .rainEnd:
                return "\(date) \(area)에는 " + endSentence(report, day: day)
            case .temperature where day == 0:
                let feels = current.feels.flatMap { abs($0 - current.temperature) >= 2 ? ", 체감은 \(degrees($0))" : nil } ?? ""
                return "지금 \(area)의 기온은 \(degrees(current.temperature))\(feels)예요. 오늘은 \(range)예요."
            case .temperature:
                return "\(date) \(area)의 기온은 \(range)예요."
            default:
                let start = day == 0 ? "지금 \(area)의 기온은 \(degrees(current.temperature))이고 \(sky(current.code).verb). 오늘은 \(range)예요."
                    : "\(date) \(area)의 날씨는 \(sky(code).noun), \(range)예요."
                return start + " " + rainSentence(rain, day: day, now: hourNow(report), sky: current.code)
            }
        }
    }

    static func dust(_ question: WeatherQuestion, area: String, air: AirReport, hour: Int, now: Date, calendar: Calendar) -> String? {
        let day: Int
        switch question.days {
        case .next: return nil
        case .span(let from, let to, _):
            // "이번 주말 미세먼지 어때": every day in one short sentence
            let days = (max(0, from)...max(0, from, to)).compactMap { offset -> String? in
                let hours = (offset * hoursPerDay)..<((offset + 1) * hoursPerDay)
                guard let coarse = mean(air.hourly.coarse, hours), let fine = mean(air.hourly.fine, hours) else { return nil }
                return "\(name(of: offset, now: now, calendar: calendar)) 미세먼지 \(grade(coarse: coarse)), 초미세먼지 \(grade(fine: fine))."
            }
            return days.isEmpty ? nil : "\(area)의 예보예요. " + days.joined(separator: " ") + " 측정소 값이 아니라 예보 계산값이에요."
        case .day(let one): day = one
        }
        guard (0...WeatherQuestion.maxDustDay).contains(day) else { return nil }
        let range = day == 0 ? hour..<(hour + 1) : (day * hoursPerDay)..<((day + 1) * hoursPerDay)
        guard let coarse = mean(air.hourly.coarse, range), let fine = mean(air.hourly.fine, range) else { return nil }
        let when = day == 0 ? "지금" : name(of: day, now: now, calendar: calendar)
        return "\(when) \(area)의 미세먼지는 \(grade(coarse: coarse)), 초미세먼지는 \(grade(fine: fine)) 수준이에요. 농도는 \(Int(coarse.rounded())), \(Int(fine.rounded()))이고, 측정소 값이 아니라 예보 계산값이에요."
    }

    /// Lists of different length in the answer of the service end nothing
    private static func at<T>(_ list: [T?], _ index: Int) -> T? { list.indices.contains(index) ? list[index] : nil }

    private static func mean(_ list: [Double?], _ hours: Range<Int>) -> Double? {
        let values = hours.filter { list.indices.contains($0) }.compactMap { list[$0] }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private static func line(_ report: WeatherReport, day: Int, now: Date, calendar: Calendar) -> String? {
        guard let low = at(report.daily.low, day), let high = at(report.daily.high, day), let code = at(report.daily.code, day) else { return nil }
        return "\(name(of: day, now: now, calendar: calendar)) \(sky(code).noun), \(degrees(low))에서 \(degrees(high))."
    }

    /// "오늘", "내일", "모레", otherwise the weekday alone within a week, with the date after that
    private static func name(of day: Int, now: Date, calendar: Calendar) -> String {
        let date = calendar.date(byAdding: .day, value: day, to: now) ?? now
        let full = CalendarSpeech.day(date, now: now, calendar: calendar)
        return day > 2 && day < 7 ? String(full.split(separator: " ").last ?? "") : full
    }

    /// For Claude (tool `weather`): every day and the next two days in steps of three hours
    static func forClaude(area: String, report: WeatherReport, air: AirReport?) -> String {
        func text(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))" } ?? "?" }
        let hour = hourNow(report)
        let days = report.daily.time.indices.map { day in
            "\(report.daily.time[day]): \(at(report.daily.code, day).map { sky($0).noun } ?? "?"), \(text(at(report.daily.low, day)))..\(text(at(report.daily.high, day))) C, rain chance \(text(at(report.daily.chance, day)))%"
        }
        let hours = stride(from: hour, to: hour + 2 * hoursPerDay, by: 3).filter { report.hourly.temperature.indices.contains($0) && report.hourly.code.indices.contains($0) }.map { index in
            "\(index / hoursPerDay == 0 ? "today" : "day+\(index / hoursPerDay)") \(index % hoursPerDay):00 \(text(report.hourly.temperature[index])) C \(report.hourly.code[index].map { sky($0).noun } ?? "?") \(text(report.hourly.chance[index]))%"
        }
        let dust = air.flatMap { air -> String? in
            guard air.hourly.coarse.indices.contains(hour), let coarse = air.hourly.coarse[hour], air.hourly.fine.indices.contains(hour), let fine = air.hourly.fine[hour] else { return nil }
            return "Fine dust now (model, not a measuring station): PM10 \(text(coarse)) \(grade(coarse: coarse)), PM2.5 \(text(fine)) \(grade(fine: fine))"
        }
        return ["Forecast for \(area) (Open-Meteo, local time). Now: \(text(report.current.temperature)) C, \(sky(report.current.code).noun).",
                days.joined(separator: "\n"), "Hours: " + hours.joined(separator: "; "), dust].compactMap { $0 }.joined(separator: "\n")
    }

    /// Where today's hour stands in the air model's list
    static func hour(of report: WeatherReport) -> Int { hourNow(report) }
}

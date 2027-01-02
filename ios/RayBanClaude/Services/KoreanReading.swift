import Foundation

/// Writes figures, units and foreign abbreviations the way they are said in Korean, for the app's own voice
/// (`NaturalVoice`): given "12.5km" or "ISO 14001" as they stand it mumbles, given "십이 점 오 킬로미터" it reads them
/// clearly (tried with the real model, 2026-12-25). The iPhone's own voice needs none of this.
/// Every pattern has an example; try them at regex101.com (flavour: PCRE).
enum KoreanReading {
    static func spoken(_ text: String) -> String {
        var out = text
        for (from, to) in signs { out = out.replacingOccurrences(of: from, with: to) }
        // "https://…", "a@b.kr"
        out = replace(#"https?://\S+|www\.\S+"#, in: out) { _ in "링크" }
        out = replace(#"[\w.+-]+@[\w-]+\.[\w.-]*\w"#, in: out) { _ in "메일 주소" }
        out = brackets(out)
        out = marks(out)
        out = lexicon(out)
        out = codes(out)
        out = years(out)
        out = phones(out)
        out = names(out)
        out = datesAndTimes(out)
        out = ranges(out)
        out = numbers(out)
        out = largeUnits(out)
        out = particles(out)
        out = abbreviations(out)
        return clean(out)
    }

    // MARK: What stands in a book

    /// "군주(君主)는" was said as "군주, 는", with a pause in the middle of the word. Chinese characters are not said at all, and the particle
    /// behind a bracket goes to its word: "마키아벨리(1469~1527)는" → "마키아벨리는, 1469~1527,"
    private static func brackets(_ text: String) -> String {
        // "「군주론」은", "“자유”라는": the particle belongs to the word, without a space between them
        let text = replace(#"(?<=[가-힣A-Za-z0-9])[」』〉》”’"'](?=[가-힣])"#, in: text) { _ in "" }
        // "(君主)", "[論語]"
        let plain = replace(#"\s?[(\[][\p{Han}\s,·]+[)\]]"#, in: text) { _ in "" }
        // "로마(Roma)에서", not "(가) 항" and not "기준(50ppm) 이상"
        return replace(#"([가-힣])(\([^()]{1,60}\))(은|는|이|가|을|를|의|에|에서|에게|로|으로|와|과|도|만|까지|부터|보다|처럼|이나|나|이며|며|이라는|라는|이라고|라고|예요|이에요)(?=[\s.,!?]|$)"#, in: plain) { part in
            part[1] + part[3] + part[2]
        }
    }

    /// Signs that were dropped without a word, or spelled letter by letter
    private static func marks(_ text: String) -> String {
        var out = text
        for (index, sign) in "①②③④⑤⑥⑦⑧⑨⑩⑪⑫⑬⑭⑮".enumerated() { out = out.replacingOccurrences(of: String(sign), with: "\(index + 1), ") }
        for (index, sign) in "ⅠⅡⅢⅣⅤⅥⅦⅧⅨⅩⅪⅫ".enumerated() { out = out.replacingOccurrences(of: String(sign), with: String(index + 1)) }
        // "제II장", "나폴레옹 III세", not "X세대"
        out = replace(#"(제\s?)?(?<![A-Za-z])([IVX]{1,5})(?=\s?(?:세(?!대|트|계|기)|장|부(?!터)|권|편|막|절))"#, in: out) { part in roman(part[2]).map { part[1] + String($0) } ?? part[0] }
        // "B2층" is below the ground, "x축" an axis
        out = replace(#"(?<![A-Za-z])B([1-9])(?=층)"#, in: out) { "지하 " + $0[1] }
        out = replace(#"(?<![A-Za-z])([xyz])(?=축|좌표)"#, in: out) { ["x": "엑스", "y": "와이", "z": "제트"][$0[1]] ?? $0[1] }
        // "1·2권", "3·4장": parts of a book, both with 일, 이, 삼
        out = replace(#"(?<![\d·])(\d{1,2})·(\d{1,2})(?=권|장|부|호|차)"#, in: out) { sino($0[1]) + ", " + sino($0[2]) }
        // "말 20필", "고기 3근", not "3필지" and not "2근린"
        out = replace(#"(?<![\d.,])(\d{1,2})\s?(필|근)(?=[의을를은는이과도,.\s]|$)"#, in: out) { native(Int($0[1]) ?? 0) + " " + $0[2] }
        // "p. 35", "pp. 35-40"
        out = replace(#"(?<![A-Za-z])pp?\.\s?(\d+)(?:\s?[-~]\s?(\d+))?(?:\s?쪽)?(를|는|가|와|로)?"#, in: out) { $0[1] + "쪽" + ($0[2].isEmpty ? "" : "에서 " + $0[2] + "쪽") + (Self.afterPage[$0[3]] ?? $0[3]) }
        out = replace(#"(?<![A-Za-z])vs\."#, in: out) { _ in "vs" }
        // "B.C. 264년", "A.D. 79", "BC 247~183"
        out = replace(#"(?<![A-Za-z])B\.?\s?C\.?\s?(?:E\.?\s?)?(?=\d)"#, in: out) { _ in "기원전 " }
        out = replace(#"(?<![A-Za-z])(?:A\.?\s?D|C\.\s?E)\.?\s?(?=\d)"#, in: out) { _ in "서기 " }
        // "19C" in a book of history, "A+", "R&D"
        out = replace(#"(?<![\d.,])(1\d|2[01])[Cc](?![A-Za-z])"#, in: out) { $0[1] + "세기" }
        out = replace(#"(?<![A-Za-z])([A-F])\+(?![A-Za-z0-9+])"#, in: out) { $0[1] + " 플러스" }
        out = replace(#"(?<=[A-Z])\s?&\s?(?=[A-Z](?![a-z]))"#, in: out) { _ in "앤" }
        // "20세기 말~21세기 초"
        out = replace(#"(말|초|중반|후반|초반|무렵|경|중엽)\s?~\s?(?=\d)"#, in: out) { $0[1] + "에서 " }
        // "No.5", "No. 3"
        out = replace(#"(?<![A-Za-z])No\.\s?(?=\d)"#, in: out) { _ in "넘버 " }
        // "'27.1.2"
        out = replace(#"(?<![가-힣A-Za-z\d])['’](\d{2})\.\s?(1[0-2]|0?[1-9])\.\s?(3[01]|[12]\d|0?[1-9])(?!\d)\.?"#, in: out) { "20\($0[1]).\($0[2]).\($0[3])" }
        // "3장 16절", "3권 5장", "1막 2장": parts of a book and no sheets; "사진 3장" stays as it is
        out = replace(#"(?<![\d.,])(\d{1,3})(장|권)(?=\s?(?:\d{1,3}\s?(?:절|장|편|쪽|호)|제\s?\d))"#, in: out) { sino($0[1]) + $0[2] }
        out = replace(#"(\d{1,3}\s?(?:막|부|편)|[일이삼사오육칠팔구십]권)(\s?)(\d{1,3})장"#, in: out) { $0[1] + $0[2] + sino($0[3]) + "장" }
        // "≥ 5%", "< 10", not "<표 1>" and not "<1984>"
        out = replace(#"([≥≤＞＜]|>(?=\s?\d)|<(?![^<]*>))\s?(\d[\d,.]*\d|\d)\s?([A-Za-z%°μ/³²]{0,6})"#, in: out) { part in
            part[2] + part[3] + ([["≥", " 이상"], ["≤", " 이하"], ["＞", " 초과"], [">", " 초과"]].first { $0[0] == part[1] }?[1] ?? " 미만")
        }
        // "10 - 3", "10 ÷ 2", "2m x 3m"
        out = replace(#"(?<=\d)\s-\s(?=\d+\s?=)"#, in: out) { _ in " 빼기 " }
        out = out.replacingOccurrences(of: "÷", with: " 나누기 ")
        out = replace(#"(\d\s?(?:mm|cm|m|km)?)\s?[xX]\s?(?=\d)"#, in: out) { $0[1] + " × " }
        // "1:50,000" is a scale and no time of day
        return replace(#"(?<![\d:])1:(\d{1,3}(?:,\d{3})+)"#, in: out) { "일 대 " + $0[1] }
    }

    /// "p.35를": read as "쪽", which ends in a consonant
    private static let afterPage = ["를": "을", "는": "은", "가": "이", "와": "과", "로": "으로"]

    private static func roman(_ text: String) -> Int? {
        let values = text.compactMap { ["I": 1, "V": 5, "X": 10][$0] }
        guard !values.isEmpty, values.count == text.count else { return nil }
        return values.enumerated().reduce(0) { sum, next in sum + (next.offset + 1 < values.count && values[next.offset + 1] > next.element ? -next.element : next.element) }
    }

    /// "(1508-1512)", "1508년-1512년": years, and no telephone number
    private static func years(_ text: String) -> String {
        let pair = replace(#"(?<![\d-])([12]\d{3})\s?-\s?([12]\d{3})(?=\s?년|[)\],])"#, in: text) { part in
            (Int(part[1]) ?? 0) < (Int(part[2]) ?? 0) ? part[1] + "에서 " + part[2] : part[0]
        }
        return replace(#"(\d년)\s?-\s?(?=\d{1,4}년)"#, in: pair) { $0[1] + "에서 " }
    }

    // MARK: Words

    /// One character that stands for several
    private static let signs: [(String, String)] = [
        ("㎡", "m²"), ("㎥", "m³"), ("㎎", "mg"), ("㎍", "μg"), ("µ", "μ"), ("㎏", "kg"), ("㎞", "km"), ("㎝", "cm"), ("㎜", "mm"),
        ("ℓ", "L"), ("㏈", "dB"), ("㎾", "kW"), ("㎐", "Hz"), ("㏊", "ha"), ("℃", "°C"), ("％", "%"), ("∼", "~"), ("〜", "~"), ("～", "~"),
        ("₀", "0"), ("₁", "1"), ("₂", "2"), ("₃", "3"), ("₄", "4"), ("₅", "5"), ("₆", "6"), ("₇", "7"), ("₈", "8"), ("₉", "9"),
        ("−", "-"), ("–", "-"), ("—", ", "), ("㈜", "주식회사 "), ("(주)", "주식회사 "), ("㏙", "ppm"),
    ]

    /// Abbreviations and names that are not spelled letter by letter
    private static let words: [(String, String)] = [
        ("NATO", "나토"), ("UNESCO", "유네스코"), ("UNICEF", "유니세프"), ("NASA", "나사"), ("OPEC", "오펙"), ("APEC", "에이펙"), ("ASEAN", "아세안"), ("FIFA", "피파"), ("AIDS", "에이즈"),
        ("HACCP", "해썹"), ("LOTO", "로토"), ("IoT", "아이오티"), ("K-POP", "케이팝"), ("COVID-19", "코로나 십구"), ("KOSHA", "코샤"), ("OSHA", "오샤"), ("NIOSH", "나이오시"), ("OHSAS", "오사스"), ("REACH", "리치"), ("RoHS", "로하스"),
        ("B2B", "비투비"), ("B2C", "비투씨"), ("e-mail", "이메일"), ("email", "이메일"), ("tCO2eq", "이산화탄소 환산 톤"), ("tCO2-eq", "이산화탄소 환산 톤"), ("CO2eq", "이산화탄소 환산량"),
        ("CO2", "씨오투"), ("H2O", "에이치투오"), ("H2S", "에이치투에스"), ("SO2", "에스오투"), ("NO2", "엔오투"), ("O2", "오투"),
        ("NOx", "녹스"), ("SOx", "속스"), ("A4", "에이포"), ("5G", "파이브지"), ("5W1H", "오더블유 일에이치"), ("4K", "포케이"), ("LTE", "엘티이"),
        ("KakaoNavi", "카카오내비"), ("KakaoMap", "카카오맵"), ("KakaoTalk", "카카오톡"), ("Kakao", "카카오"), ("YouTube", "유튜브"),
        ("Claude", "클로드"), ("Meta", "메타"), ("Google", "구글"), ("Apple", "애플"), ("iPhone", "아이폰"), ("Siri", "시리"),
        ("Datwyler", "댓와일러"), ("Bluetooth", "블루투스"), ("Wi-Fi", "와이파이"), ("WiFi", "와이파이"), ("Excel", "엑셀"),
        ("PowerPoint", "파워포인트"), ("OK", "오케이"), ("vs", "대"), ("Dr.", "닥터 "), ("No.", "넘버 "),
        ("ppm", "피피엠"), ("ppb", "피피비"), ("pH", "피에이치"),
    ]

    private static func lexicon(_ text: String) -> String {
        guard hasLatin(text) else { return text }
        return words.reduce(text) { out, word in
            // Not inside a longer word: "Metal" is not "Meta". Units after a figure are left to `numbers`
            let unit = word.0.hasPrefix("pp")
            let before = unit ? #"(?<![A-Za-z0-9]|\d )"# : "(?<![A-Za-z0-9])"
            let flags = word.0.count > 3 ? "(?i)" : ""
            return replace(flags + before + NSRegularExpression.escapedPattern(for: word.0) + "(?![A-Za-z0-9])", in: out) { _ in word.1 }
        }
    }

    private static let letterNames: [Character: String] = [
        "A": "에이", "B": "비", "C": "씨", "D": "디", "E": "이", "F": "에프", "G": "지", "H": "에이치", "I": "아이", "J": "제이",
        "K": "케이", "L": "엘", "M": "엠", "N": "엔", "O": "오", "P": "피", "Q": "큐", "R": "알", "S": "에스", "T": "티",
        "U": "유", "V": "브이", "W": "더블유", "X": "엑스", "Y": "와이", "Z": "제트",
    ]

    private static func spell(_ letters: String) -> String {
        letters.map { letterNames[Character($0.uppercased())] ?? String($0) }.joined()
    }

    /// Formulas and part numbers with figures among the letters: "H2SO4", "CH4", "KS-A12"
    private static func codes(_ text: String) -> String {
        guard hasLatin(text) else { return text }
        // "H2SO4", "PM10", "PM2.5"
        return replace(#"(?<![A-Za-z0-9])([A-Z][A-Za-z]{0,3})-?(\d+(?:\.\d+)?)([A-Za-z][A-Za-z0-9]*)?(?![A-Za-z0-9])"#, in: text) { part in
            let tail = part[3].map { $0.isNumber ? digits(String($0), zero: "영") : spell(String($0)) }.joined()
            return spell(part[1]) + " " + sino(part[2]) + tail
        }
    }

    /// Capitals are spelled ("ESG", "MSDS"), other foreign words stay as they are
    private static func abbreviations(_ text: String) -> String {
        guard hasLatin(text) else { return text }
        // "ESG", "B동", but not "Hello"
        return replace(#"(?<![A-Za-z])[A-Z]{1,6}(?![A-Za-z])"#, in: text) { spell($0[0]) }
    }

    /// Figures that are said as a name
    private static func names(_ text: String) -> String {
        // "6.25 전쟁", "8·15 광복절", "12·12 사태", "1·4 후퇴": said figure by figure, without a point
        var out = replace(#"(?<![\d.])(1[0-2]|[1-9])[.·/]([12]\d|3[01]|[1-9])(?=\s?(?:운동|절|독립|만세|혁명|민주|의거|묘지|전쟁|사변|참전|광복|해방|경축|사태|사건|군사|쿠데타|정변|테러|후퇴|항쟁|선언|조치|계엄|대책|참사))"#, in: text) { part in
            (part[1].count > 1 ? sino(part[1]) : digits(part[1], zero: "영")) + (["10", "12", "20", "30"].contains(part[2]) ? sino(part[2]) : digits(part[2], zero: "영"))
        }
        // "5·18은", "12·12 때": the days everybody knows, without a word like 운동 behind them
        out = replace(#"(?<![\d.·])(3·1|4·3|4·19|5·16|5·18|6·10|6·25|6·29|8·15|9·11|10·26|12·12)(?![\d·]|\s?[가-힣]?\s?(?:권|호|장|조|항|개|명|배)(?![가-힣]))"#, in: out) { part in
            let figures = part[1].split(separator: "·").map(String.init)
            return figures.map { $0 == "10" || $0 == "12" ? sino($0) : digits($0, zero: "영") }.joined()
        }
        // "386세대", "2030세대", "911 테러": figure by figure
        out = replace(#"(?<!\d)([2-7]86|(?:[1-6]0){2})(?=\s?세대)|(?<!\d)911(?=\s?테러)"#, in: out) { digits($0[0], zero: "공") }
        // "1/4분기", "4/4분기"
        out = replace(#"(?<![\d/])([1-4])/4\s?분기"#, in: out) { digits($0[1], zero: "영") + "사분기" }
        // "중앙대로 123-45", "성서동 12-3"
        out = replace(#"([가-힣](?:로|길|동|리|가|읍|면)\s?)(\d{1,4})-(\d{1,4})(?![\d-]|\s?(?:월|일|개|명|시|분|%))"#, in: out) { $0[1] + sino($0[2]) + " 다시 " + sino($0[3]) }
        // "v3.2", "ver. 2"
        return replace(#"(?<![A-Za-z])[vV](?:er)?\.?\s?(?=\d)"#, in: out) { _ in "버전 " }
    }

    /// "12㎍/㎥예요" is written for 세제곱미터, but 마이크로그램 is what is said last: 마이크로그램이에요
    private static func particles(_ text: String) -> String {
        // "밀리그램를", "톤예요", not "데시벨로"
        replace(#"(그램|데시벨|파스칼|피피엠|톤)(예요|를|가|는|와|로)(?=[\s.,!?]|$)"#, in: text) { part in
            let isOpen = part[1] == "데시벨" || part[1] == "파스칼"
            let right = ["예요": "이에요", "를": "을", "가": "이", "는": "은", "와": "과", "로": isOpen ? "로" : "으로"]
            return part[1] + (right[part[2]] ?? part[2])
        }
    }

    // MARK: Phone numbers, dates, times

    private static func phones(_ text: String) -> String {
        // "010-1234-5678", "02-123-4567", "1588-1234"
        replace(#"(?<![\d-])(?:0\d{1,2}-\d{3,4}-\d{4}|1[5-9]\d{2}-\d{4})(?![\d-])"#, in: text) { part in
            part[0].split(separator: "-").map { digits(String($0), zero: "공") }.joined(separator: ", ")
        }
    }

    private static func datesAndTimes(_ text: String) -> String {
        // "2026-12-25", "2026.12.25.", "2026/12/25"
        var out = replace(#"(?<!\d)((?:19|20)\d{2})([-./])\s?(1[0-2]|0?[1-9])\2\s?(3[01]|[12]\d|0?[1-9])(?!\d)"#, in: text) { part in
            sino(part[1]) + "년 " + month(Int(part[3]) ?? 1) + "월 " + sino(plain(part[4])) + "일"
        }
        // "10:00~11:30"
        out = replace(#"(\d:[0-5]\d)\s?[~-]\s?(?=\d{1,2}:[0-5]\d)"#, in: out) { $0[1] + "에서 " }
        // "14:30", "9:05"
        out = replace(#"(?<![\d:])(2[0-4]|1\d|0?\d):([0-5]\d)(?::[0-5]\d)?(?![\d:])"#, in: out) { part in
            let minutes = Int(part[2]) ?? 0
            return hour(Int(part[1]) ?? 0) + " 시" + (minutes == 0 ? "" : " " + sino(String(minutes)) + " 분")
        }
        // "3:2"
        out = replace(#"(?<![\d:])(\d{1,2}):(\d{1,2})(?![\d:])"#, in: out) { sino($0[1]) + " 대 " + sino($0[2]) }
        // "12/25" is a day, "1/2" a half
        out = replace(#"(?<![\d/.])(\d{1,2})/(\d{1,2})(?![\d/.])"#, in: out) { part in
            guard let first = Int(part[1]), let second = Int(part[2]), first > 0, second > 0 else { return part[0] }
            if first <= 12, (13...31).contains(second) { return month(first) + "월 " + sino(String(second)) + "일" }
            return first < second ? sino(String(second)) + "분의 " + sino(String(first)) : sino(String(first)) + ", " + sino(String(second))
        }
        return out
    }

    /// 유월 and 시월 are the two months that are not said like their figure
    private static func month(_ number: Int) -> String {
        number == 6 ? "유" : number == 10 ? "시" : sino(String(number))
    }

    private static func hour(_ number: Int) -> String {
        (1...12).contains(number) ? native(number) : sino(String(number))
    }

    // MARK: Figures

    private static let figure = #"\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?"#

    /// What is said before and after the figure: "60km/h" is "시속 육십 킬로미터", "5mg/L" is "리터당 오 밀리그램"
    private static let units: [(String, before: String, after: String)] = [
        ("tCO2eq", "이산화탄소 환산 ", "톤"), ("tCO2-eq", "이산화탄소 환산 ", "톤"), ("tCO2e", "이산화탄소 환산 ", "톤"), ("tCO2", "이산화탄소 ", "톤"),
        ("km/h", "시속 ", "킬로미터"), ("m/s", "초속 ", "미터"),
        ("mg/m³", "세제곱미터당 ", "밀리그램"), ("mg/m3", "세제곱미터당 ", "밀리그램"),
        ("μg/m³", "세제곱미터당 ", "마이크로그램"), ("μg/m3", "세제곱미터당 ", "마이크로그램"), ("ug/m3", "세제곱미터당 ", "마이크로그램"),
        ("mg/L", "리터당 ", "밀리그램"), ("mg/kg", "킬로그램당 ", "밀리그램"), ("g/L", "리터당 ", "그램"), ("μg/L", "리터당 ", "마이크로그램"),
        ("kg/h", "시간당 ", "킬로그램"), ("kg/m³", "세제곱미터당 ", "킬로그램"), ("kg/m3", "세제곱미터당 ", "킬로그램"), ("m³/h", "시간당 ", "세제곱미터"), ("kWh", "", "킬로와트시"), ("MWh", "", "메가와트시"),
        ("kcal", "", "킬로칼로리"), ("dB(A)", "", "데시벨"), ("dB", "", "데시벨"), ("ppm", "", "피피엠"), ("ppb", "", "피피비"),
        ("%p", "", "퍼센트포인트"), ("%", "", "퍼센트"), ("°C", "", "도"), ("°F", "화씨 ", "도"), ("°", "", "도"),
        ("km²", "", "제곱킬로미터"), ("m²", "", "제곱미터"), ("m2", "", "제곱미터"), ("m³", "", "세제곱미터"), ("m3", "", "세제곱미터"),
        ("cm²", "", "제곱센티미터"), ("ha", "", "헥타르"),
        ("km", "", "킬로미터"), ("cm", "", "센티미터"), ("mm", "", "밀리미터"), ("μm", "", "마이크로미터"), ("nm", "", "나노미터"), ("m", "", "미터"),
        ("kg", "", "킬로그램"), ("mg", "", "밀리그램"), ("μg", "", "마이크로그램"), ("ng", "", "나노그램"), ("g", "", "그램"), ("t", "", "톤"),
        ("mL", "", "밀리리터"), ("ml", "", "밀리리터"), ("L", "", "리터"), ("l", "", "리터"),
        ("MPa", "", "메가파스칼"), ("kPa", "", "킬로파스칼"), ("Pa", "", "파스칼"), ("bar", "", "바"), ("psi", "", "피에스아이"),
        ("kW", "", "킬로와트"), ("MW", "", "메가와트"), ("W", "", "와트"), ("kV", "", "킬로볼트"), ("mV", "", "밀리볼트"), ("V", "", "볼트"), ("mA", "", "밀리암페어"),
        ("GHz", "", "기가헤르츠"), ("MHz", "", "메가헤르츠"), ("kHz", "", "킬로헤르츠"), ("Hz", "", "헤르츠"), ("lux", "", "럭스"),
        ("GB", "", "기가바이트"), ("MB", "", "메가바이트"), ("KB", "", "킬로바이트"), ("TB", "", "테라바이트"),
    ]

    /// Counted with 하나, 둘, 셋: "3명" is "세 명". Longer ones first, "3개월" is no "3개"
    private static let nativeCounters = ["시간", "번째", "사람", "가지", "군데", "켤레", "송이", "조각", "문장", "글자", "마리", "그릇", "방울", "그루", "자루", "바퀴", "걸음", "모금", "마디", "단어", "문단", "자리", "차례", "가구",
                                         "명", "개", "곳", "곡", "잔", "병", "장", "권", "살", "배", "건", "줄", "쌍", "벌", "통", "달", "채", "척", "끼", "칸", "시", "대"]
    /// Begin like a counter but are counted with 일, 이, 삼
    private static let sinoCounters = ["개월", "개년", "개국", "시그마", "시설", "배럴", "장애", "대비", "달러", "권역", "건물", "병동", "통신"]

    private static let unitPattern = units.map(\.0).sorted { $0.count > $1.count }.map { unit in
        NSRegularExpression.escapedPattern(for: unit) + (unit.last?.isLetter == true ? "(?![A-Za-z²³/])" : "")
    }.joined(separator: "|")
    private static let counterPattern = (sinoCounters + nativeCounters).joined(separator: "|")

    /// "3~5개" → "세 개에서 다섯 개", "30-40%" stays a pair as well
    private static func ranges(_ text: String) -> String {
        // "10~20ppm", "3개~5개", "1.5 ~ 2배", "9~18시"
        // "1950-60년대", "3-4명": a pair, too
        var text = replace(#"(?<![\d.,-])(\d{2,3}0)\s?-\s?(\d0)(?=년대)"#, in: text) { $0[1] + "~" + $0[2] }
        text = replace("(?<![\\d.,-])(\\d{1,2})\\s?-\\s?(\\d{1,2})(?=\\s?(?:명|개|시간|가지|마리|살|배|곳)(?!국))", in: text) { part in
            (Int(part[1]) ?? 0) < (Int(part[2]) ?? 0) ? part[1] + "~" + part[2] : part[0]
        }
        // "제5~8조", "제5조~제8조", "오전 9시~오후 6시", "월~금"
        text = replace(#"(제\s?)(\d{1,4})\s?~\s?(?:제\s?)?(\d{1,4})\s?([조항호장편절])"#, in: text) { $0[1] + $0[2] + $0[4] + "에서 제" + $0[3] + $0[4] }
        text = replace(#"(?<=[가-힣])~(?=[가-힣])|(?<=\d[가-힣]|\d[가-힣]{2})\s?~\s?(?=[가-힣])"#, in: text) { _ in "에서 " }
        let pattern = "(?<![\\d.,])(\(figure))\\s?(\(unitPattern)|[가-힣]{1,2})?\\s?~\\s?(\(figure))(\\s?(?:\(unitPattern))|[가-힣]{1,2})?"
        return replace(pattern, in: text) { part in
            let last = part[4].trimmingCharacters(in: .whitespaces)
            // Only what counts something belongs to both figures: "3~5는" has none
            let shared = units.contains { $0.0 == last } ? last
                : (["년대", "세기", "세트"] + nativeCounters + sinoCounters + ["쪽", "번", "호", "조", "항", "등", "위", "인", "세", "점", "절", "편", "월", "일", "년", "분", "초", "층", "회", "차", "원", "도", "주"]).first { last.hasPrefix($0) } ?? ""
            let unit = part[2].isEmpty ? shared : part[2]
            return part[1] + unit + "에서 " + part[3] + part[4]
        }
    }

    private static func numbers(_ text: String) -> String {
        // "2.1.0", "4.1.2": every part on its own
        var out = replace(#"(?<![\d.])\d+(?:\.\d+){2,}(?![\d])"#, in: text) { part in
            part[0].split(separator: ".").map { sino(String($0)) }.joined(separator: " 점 ")
        }
        // "$5", "₩1,000"
        for (sign, name) in [("\\$", "달러"), ("₩", "원"), ("€", "유로"), ("¥", "엔")] {
            out = replace("\(sign)\\s?(\(figure))((?:\\s?[천만억조])*)", in: out) { sino($0[1]) + $0[2] + " " + name }
        }
        // "7, 8명": both are counted the same way
        out = replace("(?<![\\d.,~])([1-9]),\\s?(?=([1-9])\\s?(\(counterPattern)))", in: out) { part in
            guard nativeCounters.contains(part[3]), Int(part[2]) == (Int(part[1]) ?? 0) + 1, let value = Int(part[1]) else { return part[0] }
            return native(value) + ", "
        }
        // "하루 3번", "5번 반복": how often, while "3번 출구" is a number
        out = replace(#"(?<![\d.,])(\d{1,2})번(?=\s?(?:이나|씩|만에|이상|정도|쯤|연속|모두|더(?![가-힣])|넘게|가량|반복|읽|했|해(?!당)|하(?=[고면세])|갔|왔|만났|만나|봤|보(?=[았고])|시도|찍|울|눌|두드|씻|먹|마시|쉬|다녀|걸쳐|말했|이겼|졌|실패|성공|물어|나눠|나누))"#, in: out) { part in
            native(Int(part[1]) ?? 0) + " 번"
        }
        out = replace(#"((?:하루|매일|일주일|한 주|한 달|일 년|1년|한 해|평생|지금까지|총|모두|최대|최소|적어도|벌써)(?:에|에만)?\s)(\d{1,2})번(?!\s?(?:문제|출구|버스|선수|타자|트랙|방|째|지))"#, in: out) { part in
            part[1] + native(Int(part[2]) ?? 0) + " 번"
        }
        // "119에 신고"
        out = replace(#"(?<![\d.,])(112|119|114)(?=[에로을를]|$)"#, in: out) { digits($0[1], zero: "공") }
        let pattern = "((?<![가-힣])제\\s?)?((?<![\\w가-힣)])[-+±])?(\(figure))(?:\\s?(\(unitPattern))|\\s?(\(counterPattern)))?"
        return replace(pattern, in: out) { part in
            let ordinal = part[1], sign = part[2], number = part[3], unit = part[4], counter = part[5]
            var before = ordinal
            if sign == "-" { before += unit == "°C" ? "영하 " : "마이너스 " }
            if sign == "+" { before += "플러스 " }
            if sign == "±" { before += "플러스마이너스 " }
            if let known = units.first(where: { $0.0 == unit }) {
                return known.before + before + sino(number) + " " + known.after
            }
            if !counter.isEmpty {
                return before + (ordinal.isEmpty ? counted(number, by: counter) : sino(number)) + " " + counter
            }
            return before + sino(number)
        } following: { rest, part in
            // "-5도" is a temperature, too
            if part[2] == "-", part[4].isEmpty, part[5].isEmpty, rest.hasPrefix("도") { return part[1] + "영하 " + sino(part[3]) }
            // "3대를" are three machines, "8대 위험요인" the eight big ones
            guard part[5] == "대" else { return nil }
            // "20대는" are people between twenty and thirty, whatever follows
            let age = ["10", "20", "30", "40", "50", "60", "70", "80", "90"].contains(part[3])
            let machines = !age && (rest.first.map { "가를는은도와로의.,!?".contains($0) } ?? true)
            return machines ? nil : part[1] + sino(part[3]) + "대"
        } special: { rest, part in
            // "6월", "10월"
            guard part[4].isEmpty, part[5].isEmpty, rest.first == "월", let number = Int(part[3]), number == 6 || number == 10 else { return nil }
            return month(number)
        }
    }

    /// "5만㎡", "4만km", "수천 km": the unit stands behind a word and not behind the figure
    /// Example: "4만km" – https://regex101.com/?regex=(%3F%3C%3D%5B%EC%8B%AD%EB%B0%B1%EC%B2%9C%EB%A7%8C%EC%96%B5%EC%A1%B0%5D)%5Cs%3Fkm
    private static func largeUnits(_ text: String) -> String {
        replace("(?<=[십백천만억조])\\s?(\(unitPattern))(?![A-Za-z])", in: text) { part in
            guard let unit = units.first(where: { $0.0 == part[1] }) else { return part[0] }
            return (unit.before.isEmpty ? " " : " " + unit.before) + unit.after
        }
    }

    private static func counted(_ number: String, by counter: String) -> String {
        guard nativeCounters.contains(counter), let value = Int(number.replacingOccurrences(of: ",", with: "")), value > 0 else { return sino(number) }
        switch counter {
        case "시": return hour(value)
        case "시간": return value < 20 ? native(value) : sino(number)
        case "번째": return value == 1 ? "첫" : value < 100 ? native(value) : sino(number)
        default: return value < 100 ? native(value) : sino(number)
        }
    }

    private static let digitNames = ["영", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구"]

    private static func digits(_ text: String, zero: String) -> String {
        text.compactMap(\.wholeNumberValue).map { $0 == 0 ? zero : digitNames[$0] }.joined()
    }

    /// "05" → "5"
    private static func plain(_ text: String) -> String { String(Int(text) ?? 0) }

    /// 일, 이, 삼: "12.05" → "십이 점 영오"
    static func sino(_ text: String) -> String {
        let parts = text.replacingOccurrences(of: ",", with: "").split(separator: ".", maxSplits: 1).map(String.init)
        guard let whole = parts.first else { return text }
        let spoken: String
        if let value = Int(whole), whole.count <= 16, whole == "0" || !whole.hasPrefix("0") || whole.count == 2 {
            spoken = sino(value)
        } else {
            spoken = digits(whole, zero: "공")
        }
        return parts.count == 2 ? spoken + " 점 " + digits(parts[1], zero: "영") : spoken
    }

    private static func sino(_ value: Int) -> String {
        guard value > 0 else { return "영" }
        var rest = value
        var groups: [String] = []
        for name in ["", "만", "억", "조"] where rest > 0 {
            let group = rest % 10_000
            rest /= 10_000
            guard group > 0 else { continue }
            // 14001 is "만 사천일", not "일만 사천일"
            groups.insert((group == 1 && name == "만" ? "" : thousands(group)) + name, at: 0)
        }
        return groups.joined(separator: " ")
    }

    private static func thousands(_ value: Int) -> String {
        [(1_000, "천"), (100, "백"), (10, "십"), (1, "")].map { size, name in
            let digit = value / size % 10
            if digit == 0 { return "" }
            return (digit == 1 && size > 1 ? "" : digitNames[digit]) + name
        }.joined()
    }

    /// 한, 두, 세 … 아흔아홉, as said before what is counted
    private static func native(_ value: Int) -> String {
        guard (1..<100).contains(value) else { return sino(value) }
        if value == 20 { return "스무" }
        let tens = ["", "열", "스물", "서른", "마흔", "쉰", "예순", "일흔", "여든", "아흔"][value / 10]
        return tens + ["", "한", "두", "세", "네", "다섯", "여섯", "일곱", "여덟", "아홉"][value % 10]
    }

    // MARK: The rest

    /// Only what the voice can say stays: letters, figures and the marks that make pauses
    private static func clean(_ text: String) -> String {
        // "6 = 여섯": 은 or 는 by the last syllable
        var out = replace(#"([가-힣])\s?=\s?"#, in: text) { part in
            let closed = part[1].unicodeScalars.first.map { ($0.value - 0xAC00) % 28 != 0 } ?? false
            return part[1] + (closed ? "은 " : "는 ")
        }
        for (from, to) in [("&", " 앤드 "), ("+", " 더하기 "), ("=", "는 "), ("×", " 곱하기 "), ("→", ", "), ("·", ", "), (";", ", "), ("…", ". "),
                           ("(", ", "), (")", ", "), ("[", ", "), ("]", ", "), (":", ", "), ("\n", ". "), ("/", " "), ("|", ", ")] {
            out = out.replacingOccurrences(of: from, with: to)
        }
        out = String(String.UnicodeScalarView(out.unicodeScalars.map { scalar in
            (0xAC00...0xD7A3).contains(scalar.value) || (scalar.isASCII && CharacterSet.alphanumerics.contains(scalar)) || " .,!?'".unicodeScalars.contains(scalar) ? scalar : " "
        }))
        out = replace(#"\s+"#, in: out) { _ in " " }
        out = replace(#"\s+([.,!?])"#, in: out) { $0[1] }
        // ",." and ",,": one mark is enough, the stronger one
        out = replace(#"[.,!?](?:\s?[.,!?])+"#, in: out) { part in part[0].first { "!?".contains($0) }.map(String.init) ?? (part[0].contains(".") ? "." : ",") }
        return replace(#"^[\s.,]+|[\s,]+$"#, in: out) { _ in "" }
    }

    /// What the app's own voice says, and whether that is Korean; nil = nothing it can say (another language).
    /// A footnote like "루카 리날디(Luca Rinaldi)" has more foreign letters than Korean ones: it was refused, and the iPhone's
    /// voice suddenly said it in the middle of a book (user, 2027-01-01). Now it goes without the original in the brackets
    static func sayable(_ text: String) -> (words: String, isKorean: Bool)? {
        let reading = spoken(text)
        if isKorean(reading) { return (reading, true) }
        if isEnglish(text) { return (text, false) }
        // "(Luca Rinaldi)", "[Discorsi]"
        let bare = replace(#"\s?[(\[][^()\[\]가-힣]*[A-Za-zÀ-ɏ][^()\[\]가-힣]*[)\]]"#, in: text) { _ in "" }
        let plain = bare.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en"))
        let foreign = plain.unicodeScalars.filter { CharacterSet.letters.contains($0) && !(0xAC00...0xD7A3).contains($0.value) && !(0x1100...0x11FF).contains($0.value) }
        guard foreign.allSatisfy(\.isASCII) else { return nil }
        let rest = spoken(bare)
        if rest.unicodeScalars.contains(where: { (0xAC00...0xD7A3).contains($0.value) }) { return (rest, true) }
        // "Niccolò"
        return isEnglish(plain) ? (plain, false) : nil
    }

    /// Something that can be said: at least one Korean syllable (another language stays with the iPhone's voice)
    static func isKorean(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        let hangul = letters.filter { (0xAC00...0xD7A3).contains($0.value) }.count
        return hangul > 0 && hangul * 2 >= letters.count
    }

    /// Nothing but the plain alphabet, and letters in it
    static func isEnglish(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        return !letters.isEmpty && letters.allSatisfy(\.isASCII)
    }

    /// Whole sentences, long ones at a comma: a piece has to be finished before it can be heard, so a short first
    /// piece is what makes an answer begin soon
    static func pieces(_ text: String) -> [String] {
        // The end of a sentence is followed by a space: "12.5" and "제1항.제2호" are none
        let marked = replace(#"([.!?。…]["'”’)]?)\s+|\n+"#, in: text) { $0[1] + "\u{1}" }
        return marked.split(separator: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { piece in piece.contains { $0.isLetter || $0.isNumber } }
            .flatMap(shorter)
    }

    static let longPiece = 60
    private static let shortestPiece = 12

    private static func shorter(_ sentence: String) -> [String] {
        var rest = Substring(sentence)
        var out: [String] = []
        while rest.count > longPiece {
            let window = rest.prefix(longPiece)
            let commas = window.indices.filter { index in
                window[index] == "," && window.distance(from: window.startIndex, to: index) >= shortestPiece
                    && rest.index(after: index) < rest.endIndex && rest[rest.index(after: index)] == " "
            }
            // No comma: whole up to twice the length, then at a space
            guard let cut = commas.last ?? (rest.count > 2 * longPiece ? window.lastIndex(of: " ") : nil) else { break }
            out.append(String(rest[...cut]).trimmingCharacters(in: .whitespaces))
            rest = rest[rest.index(after: cut)...]
        }
        let last = rest.trimmingCharacters(in: .whitespaces)
        return last.isEmpty ? out : out + [last]
    }

    /// The sentence is not over: it was cut at a comma
    static func goesOn(_ piece: String) -> Bool { piece.hasSuffix(",") }

    /// Longest text that is made in one go
    static let longestJoined = 90

    /// How many pieces from the front of the queue are made as one, so that short sentences do not sound like a list.
    /// - Parameter ahead: letters that are still to be heard before them. Making takes about half as long as hearing, so with
    ///   at most one and a half times as much no gap opens; with nothing ahead the first piece stays alone and is heard soon
    static func joinable(_ queue: [String], ahead: Int) -> Int {
        guard let first = queue.first else { return 0 }
        let limit = min(longestJoined, ahead * 3 / 2)
        var length = first.count
        var count = 1
        for (piece, next) in zip(queue, queue.dropFirst()) {
            length += 1 + next.count
            // A line without a mark at its end (a list, a note) keeps the pause after it, an English sentence its language
            guard length <= limit, isKorean(piece), isKorean(next), piece.last.map({ ".!?。…,".contains($0) }) == true else { break }
            count += 1
        }
        return count
    }

    private static func hasLatin(_ text: String) -> Bool { text.unicodeScalars.contains { $0.isASCII && CharacterSet.letters.contains($0) } }

    // MARK: Patterns

    private static var compiled: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()

    private static func expression(_ pattern: String) -> NSRegularExpression? {
        lock.lock()
        defer { lock.unlock() }
        if let known = compiled[pattern] { return known }
        let made = try? NSRegularExpression(pattern: pattern)
        compiled[pattern] = made
        return made
    }

    /// Every hit is replaced by what `with` makes of its parts (0 = all of it; a part that is missing is empty).
    /// `following` and `special` may decide otherwise, knowing what comes after the hit
    private static func replace(_ pattern: String, in text: String, with: ([String]) -> String,
                                following: ((Substring, [String]) -> String?)? = nil,
                                special: ((Substring, [String]) -> String?)? = nil) -> String {
        guard let expression = expression(pattern) else { return text }
        var out = ""
        var position = text.startIndex
        for hit in expression.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let range = Range(hit.range, in: text), range.lowerBound >= position else { continue }
            let parts = (0..<hit.numberOfRanges).map { index in Range(hit.range(at: index), in: text).map { String(text[$0]) } ?? "" }
            let rest = text[range.upperBound...]
            out += text[position..<range.lowerBound]
            out += following?(rest, parts) ?? special?(rest, parts) ?? with(parts)
            position = range.upperBound
        }
        return out + text[position...]
    }
}

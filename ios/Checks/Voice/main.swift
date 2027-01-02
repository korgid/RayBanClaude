import Foundation

// Checks for the app's own voice, run by the build before the app is compiled:
//   swiftc -import-objc-header Engine/Bridging-Header.h -I <engine>/include -L <engine>/lib -lsherpa-onnx-c-api \
//          RayBanClaude/Services/KoreanReading.swift RayBanClaude/Services/NaturalVoice.swift \
//          RayBanClaude/Services/MeetingTranscriber.swift RayBanClaude/Services/MeetingChunker.swift Checks/Voice/main.swift
//   voice-checks [<folder with the voice> <sensevoice.onnx> <tokens.txt>]
// Without arguments only the wording is checked. With them the real voice speaks and the meeting's recognition listens to it.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("1. Figures, units and abbreviations as they are said")
let readings: [(String, String)] = [
    ("회사까지 자동차로 24분, 12.5km입니다.", "회사까지 자동차로 이십사분, 십이 점 오 킬로미터입니다."),
    ("10ppm은 0.001%와 같습니다.", "십 피피엠은 영 점 영영일 퍼센트와 같습니다."),
    ("ppm은 농도 단위예요.", "피피엠은 농도 단위예요."),
    ("ISO 14001 심사는 1월 15일 오후 2시 30분이에요.", "아이에스오 만 사천일 심사는 일월 십오일 오후 두 시 삼십분이에요."),
    ("ISO 45001:2018", "아이에스오 사만 오천일, 이천십팔"),
    ("산업안전보건법 제38조제1항제2호", "산업안전보건법 제삼십팔조제일항제이호"),
    ("제23조의2를 보세요.", "제이십삼조의이를 보세요."),
    ("2026-12-25 14:30", "이천이십육년 십이월 이십오일 십사 시 삼십 분"),
    ("9:00에 만나요", "아홉 시에 만나요"),
    ("6월과 10월, 3개월", "유월과 시월, 삼 개월"),
    ("직원 3명과 사과 20개", "직원 세 명과 사과 스무 개"),
    ("21명, 120명", "스물한 명, 백이십 명"),
    ("2시간 뒤, 24시간 안에", "두 시간 뒤, 이십사 시간 안에"),
    ("1번째와 3번째", "첫 번째와 세 번째"),
    ("3~5개", "세 개에서 다섯 개"),
    ("10~20ppm", "십 피피엠에서 이십 피피엠"),
    ("9~18시에 열어요", "아홉 시에서 십팔 시에 열어요"),
    ("소음은 85dB(A) 이하", "소음은 팔십오 데시벨 이하"),
    ("농도는 5mg/L, 속도는 60km/h", "농도는 리터당 오 밀리그램, 속도는 시속 육십 킬로미터"),
    ("미세먼지 35㎍/㎥", "미세먼지 세제곱미터당 삼십오 마이크로그램"),
    ("기온은 -5℃예요", "기온은 영하 오 도예요"),
    ("매출은 1,234만 원", "매출은 천이백삼십사만 원"),
    ("12만5000원", "십이만오천원"),
    ("3억 2천만 원", "삼억 이천만 원"),
    ("$50를 넘었어요", "오십 달러를 넘었어요"),
    ("010-1234-5678", "공일공, 일이삼사, 오육칠팔"),
    ("119에 신고하세요", "일일구에 신고하세요"),
    ("12/25에 봐요. 1/2만 남았어요.", "십이월 이십오일에 봐요. 이분의 일만 남았어요."),
    ("MSDS와 ESG, KOSHA 가이드", "엠에스디에스와 이에스지, 코샤 가이드"),
    ("H2SO4와 CO2", "에이치 이에스오사와 씨오투"),
    ("PM2.5 농도", "피엠 이 점 오 농도"),
    ("면적은 25m²", "면적은 이십오 제곱미터"),
    ("버전 2.1.0", "버전 이 점 일 점 영"),
    ("차 3대가 있고 8대 위험요인이 있어요", "차 세 대가 있고 팔대 위험요인이 있어요"),
    ("봉은사로 524로 안내해요", "봉은사로 오백이십사로 안내해요"),
    ("3.2% 늘었고 1.5배예요", "삼 점 이 퍼센트 늘었고 일 점 오 배예요"),
    ("“네”라고 하세요 🙂", "네라고 하세요"),
    ("Kakao 지도(회사)", "카카오 지도, 회사"),
    ("3:2로 이겼어요", "삼 대 이로 이겼어요"),
    ("https://a.kr/b?c=1 참고", "링크 참고"),
    ("틀립니다. 기준은 500럭스예요.", "틀립니다. 기준은 오백럭스예요."),
    ("문제 3개, 5달러, 제3장", "문제 세 개, 오 달러, 제삼 장"),
    ("1대1로 만나요", "일대일로 만나요"),
    ("내일 일정은 2건이에요. 오전 9시 회의, 낮 12시 점심, 3시 30분 심사예요.", "내일 일정은 두 건이에요. 오전 아홉 시 회의, 낮 열두 시 점심, 세 시 삼십분 심사예요."),
    ("12월 26일 토요일, 1건뿐이에요.", "십이월 이십육일 토요일, 한 건뿐이에요."),
    ("PM10은 35㎍/㎥예요. 100mg/L를 넘어요.", "피엠 십은 세제곱미터당 삼십오 마이크로그램이에요. 리터당 백 밀리그램을 넘어요."),
    ("85dB(A)를 넘으면 안 돼요.", "팔십오 데시벨을 넘으면 안 돼요."),
    ("CO₂ 배출량은 3tCO₂eq예요.", "씨오투 배출량은 이산화탄소 환산 삼 톤이에요."),
    ("10:00~11:30 회의예요.", "열 시에서 열한 시 삼십 분 회의예요."),
    ("6.25 전쟁과 8·15 광복절, 길이는 6.25m예요.", "육이오 전쟁과 팔일오 광복절, 길이는 육 점 이오 미터예요."),
    ("중앙대로 123-45예요.", "중앙대로 백이십삼 다시 사십오예요."),
    ("낮 기온은 -5도예요.", "낮 기온은 영하 오도예요."),
    ("220V 전기, 앱 v3.2, B2B e-mail", "이백이십 볼트 전기, 앱 버전 삼 점 이, 비투비 이메일"),
    ("네.", "네."),
    ("", ""),
    ("하루 3번 먹어요.", "하루 세 번 먹어요."),
    ("일주일에 2번 이상", "일주일에 두 번 이상"),
    ("3번 출구, 3번 문제", "삼번 출구, 삼번 문제"),
    ("5번 반복해요.", "다섯 번 반복해요."),
    ("5, 6명이 왔어요.", "다섯, 여섯 명이 왔어요."),
    ("나무 3그루, 연필 2자루, 4단어", "나무 세 그루, 연필 두 자루, 네 단어"),
    ("군주(君主)는 백성을 생각해요.", "군주는 백성을 생각해요."),
    ("한니발(Hannibal)은 로마를 이겼어요.", "한니발은, Hannibal, 로마를 이겼어요."),
    ("제II장과 루이 XIV세", "제이 장과 루이 십사세"),
    ("제Ⅲ장이에요.", "제삼 장이에요."),
    ("① 첫째 ② 둘째", "일, 첫째 이, 둘째"),
    ("NATO와 UNESCO", "나토와 유네스코"),
    ("10.26 사태, 12.12 군사반란, 5.16 군사정변", "십이육 사태, 십이십이 군사반란, 오일육 군사정변"),
    ("9·11 테러, 1.4 후퇴", "구일일 테러, 일사 후퇴"),
    ("1508년-1512년, (1508-1512)", "천오백팔년에서 천오백십이년, 천오백팔에서 천오백십이"),
    ("1:50,000 지도", "일 대 오만 지도"),
    ("4/4분기", "사사분기"),
    ("p.35를 보세요", "삼십오쪽을 보세요"),
    ("로마 vs. 카르타고", "로마 대 카르타고"),
    ("B.C. 264년", "기원전 이백육십사년"),
    ("한니발(BC 247~183)은", "한니발은, 기원전 이백사십칠에서 백팔십삼"),
    ("A.D. 79년", "서기 칠십구년"),
    ("No.5와 No. 3", "넘버 오와 넘버 삼"),
    ("3장 16절, 3권 5장, 1막 2장", "삼장 십육절, 삼권 오장, 일막 이장"),
    ("사진 3장과 책 3권", "사진 세 장과 책 세 권"),
    ("3차례 이겼어요", "세 차례 이겼어요"),
    ("2곡과 2가구", "두 곡과 두 가구"),
    ("3개국이 참여했어요", "삼 개국이 참여했어요"),
    ("20~30대 청년", "이십대에서 삼십대 청년"),
    ("2대의 차와 10대의 꿈", "두 대의 차와 십대의 꿈"),
    ("14~16세기", "십사세기에서 십육세기"),
    ("1960~70년대", "천구백육십년대에서 칠십년대"),
    ("1950-60년대", "천구백오십년대에서 육십년대"),
    ("3-4명이 왔어요", "세 명에서 네 명이 왔어요"),
    ("제5조~제8조", "제오조에서 제팔조"),
    ("제5~8조", "제오조에서 제팔조"),
    ("오전 9시~오후 6시", "오전 아홉 시에서 오후 여섯 시"),
    ("월~금", "월에서 금"),
    ("≥ 5%", "오 퍼센트 이상"),
    ("<표 1>", "표 일"),
    ("3 × 4 = 12", "삼 곱하기 사는 십이"),
    ("5 + 3 = 8", "오 더하기 삼은 팔"),
    ("10 - 3 = 7, 10 ÷ 2", "십 빼기 삼은 칠, 십 나누기 이"),
    ("25kg/m3", "세제곱미터당 이십오 킬로그램"),
    ("'27.1.2 시행", "이천이십칠년 일월 이일 시행"),
    ("5만㎡의 땅", "오만 제곱미터의 땅"), ("4만km를 걸었다", "사만 킬로미터를 걸었다"), ("5·18은", "오일팔은"), ("12·12 때", "십이십이 때"), ("386세대", "삼팔육세대"), ("2030세대", "이공삼공세대"),
    ("911 테러", "구일일 테러"), ("2권 3호", "이권 삼호"), ("1·2권", "일, 이권"), ("x축과 y축", "엑스축과 와이축"), ("B2층", "지하 이층"), ("말 20필과", "말 스무 필과"), ("3필지", "삼필지"),
    ("19C 말", "십구세기 말"), ("A+를", "에이 플러스를"), ("R&D와", "알앤디와"), ("20세기 말~21세기 초", "이십세기 말에서 이십일세기 초"), ("B.C.E. 44", "기원전 사십사"), ("5W1H", "오더블유 일에이치"),
    ("LOTO와 IoT", "로토와 아이오티"),
    ("「군주론」은 짧아요. 『논어』를 읽어요.", "군주론은 짧아요. 논어를 읽어요."),
]
for (text, wanted) in readings {
    let got = KoreanReading.spoken(text)
    check(got == wanted, "\(text) → \(got)" + (got == wanted ? "" : "   (wanted: \(wanted))"))
}

print("2. Whatever comes in: nothing unsayable goes out, and nothing crashes")
do {
    let odd = ["12.", ".5", "1,2,3", "1,23", "99999999999999999999", "0", "00", "007", "-", "~", "3~", "~5개", "5대", "0시", "25:99", "100/0", "A", "a1b2c3",
               "🙂🙂", "\u{0}", "제", "제3", "3제", "%", "1%%", "１２３", "½", "1e5", "((()))", String(repeating: "1", count: 300), String(repeating: "가나다 ", count: 400)]
    check(odd.allSatisfy { text in !KoreanReading.spoken(text).contains { $0.isASCII && $0.isNumber } || text == "a1b2c3" || text == "1e5" }, "no figure is left over in odd input")
    odd.forEach { _ = KoreanReading.pieces($0) }
    check(KoreanReading.isKorean("카카오맵을 열었어요") && !KoreanReading.isKorean("Opening the map") && !KoreanReading.isKorean("123"), "another language is left to the iPhone's voice")
    let foreignNote = KoreanReading.sayable("루카 리날디(Luca Rinaldi)는 황제 막시밀리안의 조언자(consigliere imperiale)였다.")
    check(foreignNote?.isKorean == true && foreignNote?.words.contains("루카 리날디") == true && foreignNote?.words.contains("Rinaldi") == false, "more foreign letters than Korean ones: \(foreignNote?.words ?? "-")")
    check(KoreanReading.sayable("대신(ministro)을 선임하는 일은 중요합니다.")?.words.contains("ministro") == true, "a word in the middle stays")
    check(KoreanReading.sayable("Niccolò Machiavelli")?.isKorean == false && KoreanReading.sayable("Niccolò Machiavelli 著") == nil && KoreanReading.sayable("会議を始めます") == nil && KoreanReading.sayable("🙂") == nil, "names with accents, but no Chinese or Japanese")
}

print("3. Pieces: the first one is short, nothing is lost")
do {
    let two = KoreanReading.pieces("거리는 12.5km예요. 지금 출발하면 9시에 도착해요! 갈까요?")
    check(two == ["거리는 12.5km예요.", "지금 출발하면 9시에 도착해요!", "갈까요?"], "sentence by sentence (\(two))")
    let long = "사업주는 근로자가 추락하거나 넘어질 위험이 있는 장소에서 작업을 할 때에는, 작업발판을 설치해야 하고, 그것이 어려우면 추락방호망을 설치하거나, 근로자에게 안전대를 착용하도록 해야 합니다."
    let parts = KoreanReading.pieces(long)
    check(parts.count >= 2 && parts.allSatisfy { $0.count <= KoreanReading.longPiece }, "a long sentence at its commas (\(parts.map(\.count)))")
    check(parts.joined(separator: " ") == long, "and all of it is there")
    let endless = String(repeating: "가나다라 ", count: 60)
    check(KoreanReading.pieces(endless).joined(separator: " ") == endless.trimmingCharacters(in: .whitespaces), "without any mark: at spaces, nothing lost")
    let memo = "준비물:\n- 안전모 3개\n- MSDS 사본\n\n1) 09:30 집합\n2) 현장 점검"
    check(KoreanReading.pieces(memo).map(KoreanReading.spoken) == ["준비물", "안전모 세 개", "엠에스디에스 사본", "일, 아홉 시 삼십 분 집합", "이, 현장 점검"],
          "a calendar note line by line (\(KoreanReading.pieces(memo).map(KoreanReading.spoken)))")
    check(KoreanReading.pieces(" \n. ").isEmpty, "nothing to say is no piece")
    let answer = ["내일은 흐려요.", "기온은 3도예요.", "바람이 불어요.", "우산은 두고 가셔도 돼요."]
    check(KoreanReading.joinable(answer, ahead: 0) == 1, "nothing is heard yet: the first sentence alone")
    check(KoreanReading.joinable(Array(answer.dropFirst()), ahead: 8) == 1, "little is still to be heard: no waiting for a long piece")
    check(KoreanReading.joinable(answer, ahead: 100) == 4, "short sentences in one go while a long one is heard")
    let sentence = String(repeating: "가", count: 39) + "."
    check(KoreanReading.joinable([sentence, sentence, sentence], ahead: 500) == 2, "never more than \(KoreanReading.longestJoined) letters")
    check(KoreanReading.joinable(["안전모 세 개", "장갑 두 개"], ahead: 100) == 1, "the lines of a list keep their pause")
    check(KoreanReading.joinable(["좋아요.", "See you.", "네."], ahead: 100) == 1 && KoreanReading.joinable(["See you.", "네."], ahead: 100) == 1, "an English sentence stays alone")
    check(KoreanReading.joinable([], ahead: 100) == 0 && KoreanReading.joinable(["네."], ahead: 100) == 1, "an empty queue, a single piece")
    check(parts.dropLast().allSatisfy(KoreanReading.goesOn) && parts.last.map(KoreanReading.goesOn) == false, "a piece cut at a comma is known as such")
}

func letters(_ text: String) -> String { String(text.filter { $0.isLetter || $0.isNumber }) }

/// Steps from one text to the other, as a share of the first
func difference(_ from: String, _ to: String) -> Double {
    let a = Array(from), b = Array(to)
    guard !a.isEmpty else { return b.isEmpty ? 0 : 1 }
    var row = Array(0...b.count)
    for i in 1...a.count {
        var previous = row[0]
        row[0] = i
        for j in stride(from: 1, through: b.count, by: 1) {
            let above = row[j]
            row[j] = min(row[j] + 1, row[j - 1] + 1, previous + (a[i - 1] == b[j - 1] ? 0 : 1))
            previous = above
        }
    }
    return Double(row[b.count]) / Double(a.count)
}

check(!NaturalVoice.givesBack(free: 1_810_000_000, staysLoaded: false), "a memory warning with 1810 MB free does not take the voice away")
check(NaturalVoice.givesBack(free: 300_000_000, staysLoaded: false) && !NaturalVoice.givesBack(free: 300_000_000, staysLoaded: true), "300 MB: kept only while a book is read")
check(NaturalVoice.givesBack(free: 100_000_000, staysLoaded: true), "100 MB: given back even then")

/// The middle one of the pitches found in pieces of 40 ms
func pitch(_ sound: SpokenSound?) -> Double {
    guard let sound else { return 0 }
    let size = sound.rate / 25
    let found = stride(from: 0, to: sound.samples.count - 2 * size, by: size * 2).compactMap { start -> Double? in
        let piece = Array(sound.samples[start..<(start + 2 * size)])
        guard NaturalVoiceEngine.loudness(piece) > 0.05 else { return nil }
        let fits = stride(from: sound.rate / 400, to: sound.rate / 65, by: 4).map { lag in
            (lag, stride(from: 0, to: size, by: 4).reduce(Float(0)) { $0 + piece[$1] * piece[$1 + lag] })
        }
        return fits.max { $0.1 < $1.1 }.map { Double(sound.rate) / Double($0.0) }
    }.sorted()
    return found.isEmpty ? 0 : found[found.count / 2]
}

let arguments = CommandLine.arguments
if arguments.count >= 4 {
    print("4. The real voice, heard by the meeting's recognition")
    check(NaturalVoiceEngine(folder: arguments[1] + "/missing", threads: 2) == nil, "without its files there is no voice (and no crash)")
    guard let engine = NaturalVoiceEngine(folder: arguments[1], threads: 2),
          let ear = MeetingTranscriber(model: arguments[2], tokens: arguments[3], language: "ko", threads: 2) else {
        check(false, "voice and recognition load")
        exit(1)
    }
    // Sentences without figures: the recognition writes figures its own way
    let sentences = ["카카오내비로 안내를 시작할게요.", "이번 분기 매출은 지난해보다 늘었고, 다음 주 화요일까지 보고서를 보내 달라고 합니다.",
                     "네, 듣고 있어요.", "회의듣기를 종료하고 요약을 저장했어요."]
    for sentence in sentences {
        let start = Date()
        guard let sound = engine.speak(sentence, speed: 1) else { check(false, "it speaks: \(sentence)"); continue }
        let work = Date().timeIntervalSince(start)
        let seconds = Double(sound.samples.count) / Double(sound.rate)
        let heard = ear.transcribe(NaturalVoiceEngine.resampled(sound, to: 16_000))
        let off = difference(letters(sentence), letters(heard))
        print(String(format: "        %.1f s of sound in %.1f s – ", seconds, work) + heard)
        check(off <= 0.2, "understood: \(sentence) (\(Int(off * 100)) % off)")
        check(seconds > 0.5 && seconds < Double(sentence.count) * 0.4, "at a normal pace")
        check(abs(sound.samples.map(abs).max() ?? 0) <= 1 && NaturalVoiceEngine.loudness(sound.samples) > 0.05, "loud enough, not clipped")
        let wave = NaturalVoiceEngine.wave(sound)
        check(wave.count == 44 + sound.samples.count * 2 && wave.prefix(4) == Data("RIFF".utf8), "a sound file the iPhone can play")
    }
    for (text, part) in [("거리는 12.5km예요.", "킬로미터"), ("오후 2시 30분에 시작해요.", "분에 시작")] {
        let heard = engine.speak(text, speed: 1).map { ear.transcribe(NaturalVoiceEngine.resampled($0, to: 16_000)) } ?? ""
        check(letters(heard).contains(letters(part)), "\(text) → \(heard)")
    }
    do {
        // With its comma a part of a sentence is another reading than a whole sentence, and both are understood
        let part = "오전에는 팀 회의가 있고", open = engine.speak(part + ",", speed: 1), closed = engine.speak(part + ".", speed: 1)
        check(open != nil && closed != nil && open?.samples != closed?.samples, "the comma of a cut sentence reaches the voice")
        let joined = "내일은 흐려요. 바람이 조금 불어요. 우산은 두고 가셔도 돼요."
        let heard = engine.speak(joined, speed: 1).map { ear.transcribe(NaturalVoiceEngine.resampled($0, to: 16_000)) } ?? ""
        check(difference(letters(joined), letters(heard)) <= 0.2, "three sentences in one go: \(heard)")
        let sound = SpokenSound(samples: [0.5, 0.5], rate: 10)
        check(NaturalVoiceEngine.delayed(sound, by: 0.2).samples == [0, 0, 0.5, 0.5] && NaturalVoiceEngine.delayed(sound, by: 0).samples == sound.samples, "a pause in front")
    }
    let gap = [Float](repeating: 0, count: 100)
    let halves = NaturalVoiceEngine.paced(SpokenSound(samples: [0.5] + gap + [0.5] + gap, rate: 100), rest: 0.3)
    check(halves.samples.count == 1 + 30 + 1 + 27 && halves.samples[31] == 0.5, "a long silence is shortened, the one at the end, too")
    let brief = NaturalVoiceEngine.paced(SpokenSound(samples: [0.5, 0, 0, 0.5], rate: 100), rest: 0.3)
    check(brief.samples.prefix(4) == [0.5, 0, 0, 0.5] && brief.samples.count == 4 + 27, "a short one stays")
    let words = [Float](repeating: 0.5, count: 5), breath = [Float](repeating: 0, count: 8), stop = [Float](repeating: 0, count: 15)
    let stopped = NaturalVoiceEngine.paced(SpokenSound(samples: words + breath + words + stop + words, rate: 100), rest: 0.28, stops: 1)
    let longer = [Float](repeating: 0, count: 28)
    let wantedSound: [Float] = [words, breath, words, longer, words].flatMap { $0 }
    check(Array(stopped.samples.prefix(51)) == wantedSound, "a full stop the voice made too short is as long as chosen, the breath stays")
    check(["왔다. 갔다.", "왔다.", "“왔다.” 그는 말했다. 3.5초였다.", "왜? 그래! 응"].map(NaturalVoiceEngine.stops) == [1, 0, 2, 2], "sentence ends within a text")
    check([0.05, 0.25, 0.45, 0.7].map { NaturalVoiceEngine.kept($0, rest: 0.18) }.enumerated().allSatisfy { abs($0.element - [0.05, 0.14, 0.18, 0.18][$0.offset]) < 0.001 }, "within a word, a breath, a full stop: each longer than the one before")
    do {
        // The explanations of a record the user found uneven (2027-01-02)
        let lines = ["고등법원의 핵심은 귀족을 누르는 일의 원성이 왕에게 오지 않게 하는 데 있어요. 평민 보호 못지않게 군주가 미움을 피하는 장치라서 높이 평가해요.",
                     "양자는 인민과 병사예요. 평온을 바라는 인민과 호전적인 군주를 바라는 병사의 요구가 서로 어긋난다는 뜻이에요.",
                     "미움을 아예 피할 수 없을 때의 우선순위를 말해요. 다수의 미움을 먼저 피하되, 안 되면 가장 힘센 집단의 미움을 피하라는 것이라 상대는 힘에 따라 정해져요.",
                     "144쪽 아래에서 다섯 번째 줄, 그가 파멸에 이르게."]
        func silences(_ sound: SpokenSound) -> [Double] {
            // As the ear does, in steps of 5 ms: loud enough or not
            let step = sound.rate / 200
            var (all, length) = ([Double](), 0)
            for start in stride(from: 0, to: sound.samples.count - step, by: step) {
                let part = sound.samples[start..<(start + step)], level = (part.reduce(0) { $0 + $1 * $1 } / Float(step)).squareRoot()
                if level > 0.012 { all.append(Double(length * step) / Double(sound.rate)); length = 0 } else { length += 1 }
            }
            return all.filter { $0 > 0.02 }
        }
        for (rest, voice) in [(0.18, Int32(6)), (0.28, 6), (0.18, 0)] {
            let sounds = lines.compactMap { engine.speak($0, speed: 1, rest: rest, voice: voice) }
            let longest = sounds.prefix(3).map { silences($0).max() ?? 0 }
            check(longest.allSatisfy { abs($0 - rest) < 0.05 }, "a full stop lasts as long as chosen, \(rest) s, voice \(voice + 1): \(sounds.prefix(3).map { silences($0).map { String(format: "%.2f", $0) }.joined(separator: " ") })")
            let levels = sounds.map { 20 * log10(Double(NaturalVoiceEngine.spokenLoudness($0))) }
            check((levels.max() ?? 0) - (levels.min() ?? 0) < 1 && sounds.allSatisfy { ($0.samples.map(abs).max() ?? 1) < 0.96 }, "every sentence equally loud: \(levels.map { String(format: "%.1f", $0) }) dB")
        }
    }
    let english = engine.speak("Thank you very much for your help today.", speed: 1).map { ear.transcribe(NaturalVoiceEngine.resampled($0, to: 16_000)) } ?? ""
    check(english.lowercased().contains("thank you"), "an English sentence in between: \(english)")
    check(engine.speak("会議を始めます", speed: 1) == nil, "another language is left to the iPhone's voice")
    check(engine.speak("🙂", speed: 1) == nil, "nothing sayable gives no sound")

    func tempo(_ text: String, _ speed: Float, rest: TimeInterval? = 0.28, voice: Int32 = NaturalVoiceEngine.voice) -> Double {
        guard let sound = engine.speak(text, speed: speed, rest: rest, voice: voice) else { return 0 }
        let step = sound.rate / 50
        let voiced = stride(from: 0, to: sound.samples.count - step, by: step).filter { NaturalVoiceEngine.loudness(Array(sound.samples[$0..<($0 + step)])) > 0.01 }.count
        return Double(NaturalVoiceEngine.syllables(in: KoreanReading.spoken(text))) * 50 / Double(max(voiced, 1))
    }
    for speed: Float in [0.5, 0.7, 1.5, 2] {
        let slow = "그리고 대신은 군주를 속일 수 없다는 점을 알기 때문에 처신을 잘하려고 노력해요."
        let heard = engine.speak(slow, speed: speed, rest: 0.28).map { ear.transcribe(NaturalVoiceEngine.resampled($0, to: 16_000)) } ?? ""
        check(difference(letters(slow), letters(heard)) <= 0.15, "at \(speed) still understood: \(heard)")
    }
    do {
        // The explanations in a man's voice (number 7 of the samples), out of the same file
        let note = "여기서 군주는 신하의 속마음을 믿지 말고 행동을 보라는 뜻이에요."
        let man = engine.speak(note, speed: 0.8, rest: 0.28, voice: 6), woman = engine.speak(note, speed: 0.8, rest: 0.28)
        let heard = man.map { ear.transcribe(NaturalVoiceEngine.resampled($0, to: 16_000)) } ?? ""
        check(difference(letters(note), letters(heard)) <= 0.15, "the voice of the explanations is understood: \(heard)")
        check(pitch(man) > 60 && pitch(man) * 1.3 < pitch(woman), String(format: "and much lower than the book's: %.0f and %.0f Hz", pitch(man), pitch(woman)))
        let tempos = [note, "참소는 남을 헐뜯는 말이에요."].map { tempo($0, 0.8, voice: 6) / 0.8 }
        check(tempos.allSatisfy { (5.6...7.5).contains($0) }, "at the tempo that was chosen: \(tempos.map { String(format: "%.1f", $0) })")
    }
    for speed: Float in [1, 0.7] {
        let tempos = ["째는 무용지물입니다.", "그는 왔다.", "제22장 군주의 측근 신하들", "그리고 대신은 자신이 군주를 속일 수 없다는 점을 알기 때문에 처신을 잘하려고 노력하게 됩니다."].map { tempo($0, speed) / Double(speed) }
        // Four syllables last 0.7 s: a tenth of a second more or less at the edges is 15 %. Unstretched they had 10.6 at 70 %
        check(tempos.enumerated().allSatisfy { ($0.offset == 1 ? 5.5...8.7 : 5.8...7.3).contains($0.element) }, "every sentence of a book at the same tempo, slowly, too: \(tempos.map { String(format: "%.1f", $0) })")
    }

    do {
        // Notices and answers, which have no pace of a book (user, 2027-01-02: "독서를 마칠게요의 말이 갑자기 빨라져")
        for voice: Int32 in [0, 6] {
            let lines = ["독서를 마칠게요.", "촬영할게요.", "글을 읽고 있어요.", "오른쪽을 읽을까요?", "내일 대구는 오전에 흐리고 오후부터 비가 조금 와요.", "Claude 앱을 열게요."]
            let tempos = lines.map { tempo($0, 1, rest: nil, voice: voice) }
            check(tempos.allSatisfy { (5.5...7.5).contains($0) }, "notices and answers at one tempo, voice \(voice + 1): \(tempos.map { String(format: "%.1f", $0) })")
        }
    }

    print("4b. Somebody begins to speak into a reading")
    do {
        var dice = SystemRandomNumberGenerator()
        func noise(_ seconds: Double, _ level: Float) -> [Float] { (0..<Int(seconds * 16_000)).map { _ in Float.random(in: -1...1, using: &dice) * level } }
        func events(_ sound: [Float]) -> [(at: Double, what: VoiceOnset.Event)] {
            var onset = VoiceOnset()
            return stride(from: 0, to: sound.count, by: 1024).flatMap { start in
                onset.add(Array(sound[start..<min(start + 1024, sound.count)])).map { (Double(start + 1024) / 16_000, $0) }
            }
        }
        let asked = engine.speak("이 문장은 왜 이렇게 쓴 거야?", speed: 1, rest: 0.28).map { NaturalVoiceEngine.resampled($0, to: 16_000) } ?? []
        let peak = max(asked.map(abs).max() ?? 1, 0.01)
        for level: Float in [0.3, 0.08, 0.03] {
            let found = events(noise(3, 0.001) + zip(asked, noise(4, 0.001)).map { $0 / peak * level + $1 } + noise(2, 0.001))
            check(found.first?.what == .began && found.first.map { $0.at < 3.7 } == true && found.count == 2, "heard within \(String(format: "%.2f", (found.first?.at ?? 99) - 3)) s, and its end, at level \(level)")
        }
        let page = (0..<12).flatMap { noise(0.12, 0.05 + 0.1 * Float($0 % 3)) + noise(0.03, 0.01) }
        let chime = (0..<2_560).map { Float(sin(2 * Double.pi * 1_047 * Double($0) / 16_000)) * 0.2 }
        check(events(noise(2, 0.001) + page + noise(1, 0.001) + chime + noise(1, 0.001)).isEmpty, "a page being turned and the app's own tone are nobody")
    }

    print("5. The voice as the app uses it: made in the background, the iPhone's voice steps in")
    let voice = NaturalVoice(folder: arguments[1])
    var got: [String] = []
    func wait(_ seconds: TimeInterval, until done: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    }
    voice.make("첫 번째 문장이에요.", speed: 1) { got.append($0 == nil ? "-" : "1") }
    let dropped = voice.make("이 문장은 취소돼요.", speed: 1) { _ in got.append("dropped") }
    dropped.cancel()
    voice.make("두 번째 문장이에요.", speed: 1) { got.append($0 == nil ? "-" : "2") }
    wait(60) { got.count >= 2 }
    check(got == ["1", "2"], "in order, and a cancelled one never arrives (\(got))")
    got = []
    voice.make("지금 만드는 문장이에요.", speed: 1) { _ in got.append("now") }
    voice.make("미리 만드는 첫 문장이에요.", speed: 1, ahead: true) { _ in got.append("ahead 1") }
    let due = voice.make("미리 만드는 둘째 문장이에요.", speed: 1, ahead: true) { _ in got.append("ahead 2") }
    voice.make("바로 말할 문장이에요.", speed: 1) { _ in got.append("due") }
    due.hurry()
    wait(60) { got.count >= 4 }
    check(got.last == "ahead 1" && got.firstIndex(of: "ahead 2")! < got.firstIndex(of: "due")!, "what is due goes before what is made ahead (\(got))")
    voice.release()
    got = []
    voice.make("다시 불러와요.", speed: 1) { got.append($0 == nil ? "-" : "3") }
    wait(60) { !got.isEmpty }
    check(got == ["3"], "after its memory was given back it loads again")
    let key = "voice-checks-attempts"
    UserDefaults.standard.set(1, forKey: key)
    let second = NaturalVoice(folder: arguments[1], attemptsKey: key)
    second.prepare()
    got = []
    second.make("시험이에요.", speed: 1) { got.append($0 == nil ? "-" : "4") }
    wait(60) { !got.isEmpty }
    check(got == ["4"] && UserDefaults.standard.integer(forKey: key) == 0, "one ended start is forgiven, and forgotten once it has spoken")
    UserDefaults.standard.set(2, forKey: key)
    let third = NaturalVoice(folder: arguments[1], attemptsKey: key)
    check(!third.isUsable, "after two it stays quiet")
    third.retry()
    check(third.isUsable, "until the user switches it on again")
    UserDefaults.standard.removeObject(forKey: key)
    let none = NaturalVoice(folder: arguments[1] + "/missing")
    got = []
    none.make("없어요.", speed: 1) { got.append($0 == nil ? "-" : "?") }
    wait(5) { !got.isEmpty }
    check(got == ["-"] && !none.isUsable, "without its files it says so at once")
} else {
    print("4. (no voice given – the wording alone was checked)")
}

print(failures == 0 ? "All checks passed" : "\(failures) checks failed")
exit(failures == 0 ? 0 : 1)

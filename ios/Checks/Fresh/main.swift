import Foundation

// Checks for FreshQuestion: what the app asks about without the API, and how the answer to it is understood.
var failures = 0
func check(_ ok: Bool, _ what: String) {
    if !ok { failures += 1 }
    print((ok ? "ok   " : "FAIL ") + what)
}

let names = CallNames()

["그럼 최근에 볼만한 영화 알려줘", "요즘 볼 만한 영화 추천해 줘", "영화 추천해 줘", "재미있는 드라마 추천해줘", "오늘 뉴스 알려 줘", "최신 뉴스", "오늘 환율 얼마야", "코스피 지금 얼마야",
 "산업안전보건법 최근 개정된 내용 알려줘", "화학물질관리법 개정 사항 알려줘", "중대재해처벌법 바뀐 거 있어?", "이 법 시행일이 언제부터야", "어제 야구 경기 결과 알려줘", "요즘 인기 있는 책 추천해줘",
 "이번 주말에 하는 축제 있어?", "휘발유 가격 얼마야", "로또 번호 알려줘", "박스오피스 1위 뭐야", "올해 베스트셀러 뭐야", "입법예고된 거 있어?"].forEach {
    check(FreshQuestion.needsSearch($0), "needs a search: \($0)")
}
["산업안전보건법 제38조 알려줘", "프레스 방호장치 기준 알려줘", "최근 사진 분석해 줘", "오늘 일정 알려 줘", "최근 회의 기록 읽어 줘", "오늘 날씨 어때", "뉴스를 영어로 뭐라고 해", "옛날 영화 추천해 줘",
 "90년대 영화 추천해 줘", "어제 영화 봤어", "오늘 영화 보고 왔는데 재미있었어", "근처 맛집 추천해 줘", "지금 몇 시야", "요즘 너무 피곤해", "이거 가격 얼마야", "최신이란 무슨 뜻이야", "이번 달 요금 얼마야",
 "유튜브 최신 노래 틀어 줘", "책 읽는 습관 어떻게 들여", "개정이 영어로 뭐야", "안전보건 교육 자료 문장 다듬어 줘", "집으로 가자", "오늘 할 일 알려 줘", ""].forEach {
    check(!FreshQuestion.needsSearch($0), "no search: \($0)")
}

["네가 찾아 줘", "아니, 네가 찾아 줘", "니가 검색해 줘", "내가 찾아 줘", "그냥 네가 찾아봐", "민자가 찾아 줘", "직접 찾아 줘", "네가 요즘 영화 찾아 줘", "동구 말고 네가 찾아 줘", "네가 한번 알아봐 줘"].forEach {
    check(FreshQuestion.wantsHere($0, names: names), "search here: \($0)")
    check(FreshQuestion.reply($0, to: .claude, names: names) == .searchHere, "answer, search here: \($0)")
}
["내가 찾아볼게", "네가 찾지 마", "영화 찾아 줘", "네", "요즘 영화 알려 줘"].forEach { check(!FreshQuestion.wantsHere($0, names: names), "not here: \($0)") }

["네", "응", "네, 물어봐 줘", "그래", "응 그렇게 해 줘", "동구", "동구에게 물어봐", "동구한테 물어봐 줘", "네 동구 불러 줘", "클로드 열어 줘", "좋아요", "물어봐"].forEach {
    check(FreshQuestion.reply($0, to: .claude, names: names) == .openClaude, "answer, open Claude: \($0)")
}
["찾아 줘", "아니 찾아 줘", "검색해 줘", "그냥 찾아봐"].forEach { check(FreshQuestion.reply($0, to: .claude, names: names) == .searchHere, "answer, search here: \($0)") }
["네", "응 그래", "찾아 줘", "네 찾아 줘"].forEach { check(FreshQuestion.reply($0, to: .here, names: names) == .searchHere, "locked, yes: \($0)") }
["아니", "아니요", "됐어", "아니 괜찮아", "하지 마", "물어보지 마", "동구한테 물어보지 마", "나중에 할게"].forEach {
    check(FreshQuestion.reply($0, to: .claude, names: names) == .no, "answer, no: \($0)")
    check(FreshQuestion.reply($0, to: .here, names: names) == .no, "locked, no: \($0)")
}
["오늘 날씨 어때", "아니 오늘 일정 알려 줘", "동구 날씨 어때", "집으로 가자", "어제 뉴스 알려 줘", "네 시에 일정 있어", "그만", "종료", "그냥 아는 대로 말해 줘", ""].forEach {
    check(FreshQuestion.reply($0, to: .claude, names: names) == nil, "something else: \($0)")
}

// The names from Settings
let others = CallNames(own: "은별", claude: "가온")
check(FreshQuestion.line(.claude, korean: true, names: others) == "최신 정보를 찾아야 하는 질문이에요. 가온에게 물어볼까요?", "the name from Settings is said")
check(FreshQuestion.line(.here, korean: true, names: others).hasPrefix("지금은 가온을 열 수 없어요."), "object ending after a consonant")
check(FreshQuestion.opening(korean: true, names: names).hasPrefix("동구를 열게요."), "object ending after a vowel")
check(FreshQuestion.reply("가온한테 물어봐", to: .claude, names: others) == .openClaude, "another name is understood")
check(FreshQuestion.wantsHere("은별이가 찾아 줘", names: others), "another name for this app is understood")
check([FreshQuestion.Way.claude, .here].allSatisfy { FreshQuestion.line($0, korean: true, names: names).hasSuffix("?") }, "ends as a question, so the app listens")
let offer = FreshQuestion.Offer(question: "q", way: .claude, at: Date(timeIntervalSince1970: 0), byApp: true)
check(offer.isOpen(at: Date(timeIntervalSince1970: 30)) && !offer.isOpen(at: Date(timeIntervalSince1970: 300)), "a late yes belongs to something else")

print(failures == 0 ? "all good" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)

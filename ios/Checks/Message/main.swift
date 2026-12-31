import Foundation

// Checks for questions that come as a dictated message: the real app code (HeardMessage.swift).

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

let names = CallNames()
let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

print("The name in front")
for (heard, rest) in [("민자야 오늘 날씨 어때", "오늘 날씨 어때"), ("민자 야 오늘 날씨 어때", "오늘 날씨 어때"), ("미자야 독서시작", "독서시작"), ("인자야, 독서종료", "독서종료"), ("민자야, 응", "응"),
                      ("오늘 날씨 어때", "오늘 날씨 어때"), ("민자야", "민자야"), ("인자야?", "인자야?"), ("미자 씨 전화번호가 뭐야", "미자 씨 전화번호가 뭐야"),
                      ("감자야 고구마야 뭐가 몸에 좋아", "감자야 고구마야 뭐가 몸에 좋아"), ("여자야 남자야", "여자야 남자야"), ("민자 고속도로 통행료 알려 줘", "민자 고속도로 통행료 알려 줘"), ("", "")] {
    let result = HeardMessage.withoutCall(heard, names: names)
    check(result == rest, "\(heard) → \(result)")
}
check(HeardMessage.withoutCall("은별 아 날씨 어때", names: CallNames(own: "은별")) == "날씨 어때", "another name")
check(HeardMessage.withoutCall("동구 날씨 어때", names: CallNames(own: "동구", claude: "은별")) == "동구 날씨 어때", "a district stays a place")

print("독서시작, misheard")
for text in ["독서 시자", "독서실 작", "도서 시작", "독서 시적", "독소 시작해 줘", "미자야 독서 시자"] {
    check(HeardMessage.of(text, names: names, asked: nil) == .text("독서시작"), "start: \(text)")
}
for text in ["독서 종요", "독서 존료", "도서 종료해 줘"] { check(HeardMessage.of(text, names: names, asked: nil) == .text("독서종료"), "stop: \(text)") }
for (text, command) in [("독서 종류", "독서종료"), ("독서 시간", "독서시작"), ("독소 시자", "독서시작")] {
    check(HeardMessage.of(text, names: names, asked: nil) == .confirm(command), "asked first: \(text)")
}
for text in ["독서실 위치 알려 줘", "독서실", "독서", "독서 시간이 얼마나 돼?", "독서 종류?", "독서 방법 알려 줘", "회의 시작", "회의듣기 시작", "두부 시장", "내일 날씨", "독서시작", "독서 종료", "독서실 자리 있어", "응"] {
    check(HeardMessage.of(text, names: names, asked: nil) == .text(text), "as it is: \(text)")
}

print("The reply to a question of the app")
let asked = AskedBack(heard: "독서 시간", question: "“독서시작”이라고 하신 거예요?", command: "독서시작", at: start)
for text in ["응", "네", "민자야 응", "응 맞아", "맞아요", "독서 시작"] { 
    let result = HeardMessage.of(text, names: names, asked: asked)
    check(result == .text("독서시작") || result == .text("독서 시작"), "yes: \(text)")
}
for text in ["아니", "아니야", "민자야 아니요"] { check(HeardMessage.of(text, names: names, asked: asked) == .declined, "no: \(text)") }
check(HeardMessage.of("독서종료", names: names, asked: asked) == .text("독서종료"), "a command is no refusal")
check(HeardMessage.of("내일 날씨 어때", names: names, asked: asked) == .text("내일 날씨 어때"), "a new question")
let byModel = AskedBack.from(heard: "산업 안전 법 신팔 조", answer: "산업안전보건법 18조라고 물으신 거예요? ", at: start)
check(byModel != nil && byModel?.command == nil, "the model asked back")
check(AskedBack.from(heard: "날씨", answer: "서울은 맑아요.", at: start) == nil, "an answer is not kept")
check(HeardMessage.of("응", names: names, asked: byModel) == .text("응"), "the model gets the yes")
let context = byModel?.context(for: "응") ?? ""
check(context.contains("신팔 조") && context.contains("18조라고") && context.hasSuffix("\n응"), "with what it belongs to")
if let defaults = UserDefaults(suiteName: "message-checks") {
    AskedBack.clear(in: defaults)
    check(AskedBack.fresh(in: defaults, now: start) == nil, "nothing asked")
    asked.save(in: defaults)
    check(AskedBack.fresh(in: defaults, now: at(119)) == asked, "kept for two minutes")
    check(AskedBack.fresh(in: defaults, now: at(120)) == nil, "not longer")
    check(AskedBack.fresh(in: defaults, now: at(10)) == nil, "and an old one is deleted")
}

print("The same message twice")
var repeats = MessageRepeats()
check(!repeats.isRepeat("민자야 날씨 어때", at: start), "the first one")
check(repeats.isRepeat("민자야 날씨 어때.", at: at(3)), "the same again")
check(repeats.isRepeat("민자야 날씨 어때", at: at(9)), "and once more")
check(!repeats.isRepeat("민자야 날씨 어때", at: at(10)), "said again later")
check(!repeats.isRepeat("민자야 응", at: at(12)), "something else")

print(failures == 0 ? "All message checks passed" : "\(failures) message checks FAILED")
exit(failures == 0 ? 0 : 1)

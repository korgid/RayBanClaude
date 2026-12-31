import Foundation

// What is meant for the app while it reads a book, and what is not

var failures = 0
func check(_ isRight: Bool, _ what: String) {
    print(isRight ? "  ok  \(what)" : "  FAIL \(what)")
    if !isRight { failures += 1 }
}
let start = Date(timeIntervalSince1970: 1_800_000_000)
let book = ["인간은 두려움을 불러일으키는 자보다 사랑을 베푸는 자를 해칠 때에 덜 주저합니다. 왜 그럴까요?"]
func heard(_ text: String, outLoud: Bool = false, close: Bool = true) -> ReadingTalk.Wish? {
    var talk = ReadingTalk()
    return talk.heard(text, at: start, own: book, outLoud: outLoud, close: close, names: CallNames(), isCommand: ReadingPlanner.isCommand)
}

print("Questions")
for text in ["이 문장 무슨 뜻이야?", "주저가 뭐야", "군주가 왜 미움을 받아", "쉽게 설명해 줘", "이 사람은 누구예요", "그게 무슨 뜻이에요", "내일 날씨 알려 줘"] {
    check(heard(text) == .question(text), text)
}
check(heard("민자야, 이 문장 무슨 뜻이야?", outLoud: true) == .question("이 문장 무슨 뜻이야?"), "with the name also through the loudspeaker")

print("Commands")
for text in ["조금 천천히 읽어 줘", "더 빨리 읽어 줘", "다시 읽어 줘", "설명 없이 읽어 줘", "독서종료", "설명 수준 고1로 바꿔 줘", "마침표에서 더 짧게 쉬어 줘", "계속 읽어 줘", "다음 페이지", "페이지 분석해 줘"] {
    check(heard(text) == .command(text), text)
}

print("Stop and listen")
for text in ["민자야", "잠깐만", "민자야 잠깐", "멈춰"] { check(heard(text) == .listen && heard(text, outLoud: true) == .listen, text) }

print("Not meant for the app")
for text in ["사랑을 베푸는 자를 해칠 때에", "두려움을 불러 일으키는 자", "왜 그럴까요", "음 그렇구나", "네", "밥 먹었어", "그"] { check(heard(text) == nil, "not: \(text)") }
check(heard("이 문장 무슨 뜻이야", outLoud: true) == nil, "through the loudspeaker only with the name")

check(heard("저녁 언제 먹어", close: false) == nil, "minutes after the last explanation: to someone in the room")
check(heard("민자야 저녁 뭐 먹을까", close: false) == .question("저녁 뭐 먹을까") && heard("더 빨리 읽어 줘", close: false) == .command("더 빨리 읽어 줘"), "the name and a command always count")

print("Cut in two")
var talk = ReadingTalk()
func piece(_ text: String, after seconds: TimeInterval) -> ReadingTalk.Wish? {
    talk.heard(text, at: start.addingTimeInterval(seconds), own: book, outLoud: false, close: true, names: CallNames(), isCommand: ReadingPlanner.isCommand)
}
check(piece("방금 말한 은혜라는 말이", after: 0) == nil && piece("무슨 뜻이야", after: 2) == .question("방금 말한 은혜라는 말이 무슨 뜻이야"), "put together")
check(piece("은혜라는 말이", after: 10) == nil && piece("무슨 뜻이야", after: 20) == .question("무슨 뜻이야"), "not after a long pause")

print("Shall I read on?")
for text in ["네", "응", "다시 읽어 줘", "계속 읽어", "계속해 줘", "이어서 읽어 줘", "읽어 줘"] { check(ReadingPlanner.goesOn(text) == true, text) }
for text in ["아니", "잠깐만", "아니요"] { check(ReadingPlanner.goesOn(text) == false, text) }
check(ReadingPlanner.goesOn("그럼 은혜는 무슨 뜻이야") == nil, "another question")

print(failures == 0 ? "All talk checks passed" : "\(failures) talk checks FAILED")
exit(failures == 0 ? 0 : 1)

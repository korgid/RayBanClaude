import Foundation

// "직접 읽기": what counts as being stuck, what comes back, and when a picture is taken

var failures = 0
func check(_ isRight: Bool, _ what: String) {
    print(isRight ? "  ok  \(what)" : "  FAIL \(what)")
    if !isRight { failures += 1 }
}
let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

print("Stuck")
let stuck = ["이 단어 뜻", "이 문장 좀 쉽게 말해 줘", "여기서 말하는 게 뭐야", "탁월이 뭐야", "주저가 무슨 뜻이야?", "그 결과 그들은 무슨 말이야", "이 문장 번역이 어색해", "이 문장이 이상해", "이해가 안 돼", "여기 이해가 잘 안 가",
             "이 문장 쉽게 풀어 줘", "이 부분을 자연스럽게 고쳐 줘", "이 단어 뜻 좀 알려 줘", "은혜라는 게 뭐예요", "이 문장 설명해 줘", "참주란 무엇인가요",
             "그가 한니발이야 스키피오야", "여기서 그는 누구야", "그들이 누구를 말하는 거야", "그가 한니발인지 스키피오인지"]
for text in stuck { check(OwnReading.asks(text), text) }
print("Not stuck")
for text in ["밥 먹었어", "누구세요", "그 사람 왔어", "저녁 언제 먹어", "음 그렇구나", "군주는 사랑을 받아야 합니다", "독서종료", "넘겼어", "다시 읽어 줘", "조금 천천히 읽어 줘", "페이지 사진", "네", "뭐야", "설명 시작", "오늘 날씨 알려 줘", "설명만 해 줘"] {
    check(!OwnReading.asks(text), "not: \(text)")
}

print("Heard while reading")
var talk = ReadingTalk()
func heard(_ text: String, _ seconds: TimeInterval) -> ReadingTalk.Wish? {
    talk.heard(text, at: at(seconds), own: [], outLoud: false, close: true, names: CallNames(), isCommand: ReadingPlanner.isCommand, asks: OwnReading.asks)
}
check(heard("그 결과 그들은", 0) == nil && heard("무슨 말이야", 2) == .question("그 결과 그들은 무슨 말이야"), "the words from the book and the question, with a breath in between")
check(heard("저녁 언제 먹어", 60) == nil, "said to someone in the room")
check(heard("넘겼어", 120) == .command("넘겼어") && heard("민자야", 130) == .listen, "turned, and called by name")

print("The answer")
check(OwnReading.answer("A|주저|망설인다는 뜻이에요.") == .found(ReadingNote(kind: .word, term: "주저", explanation: "망설인다는 뜻이에요.")), "a word")
if case .found(let note) = OwnReading.answer("\nA|그 결과 그들은|이렇게 읽으면 자연스러워요. 그래서 그들은 등을 돌렸어요.\n") { check(note.kind == .sentence, "a sentence") } else { check(false, "a sentence") }
check(OwnReading.answer("ELSEWHERE") == .elsewhere && OwnReading.answer("UNCLEAR") == .unclear && OwnReading.answer("") == .broken && OwnReading.answer("A|주저|") == .broken, "turned, unclear, broken")
check(OwnReading.question("주저가 뭐야", pages: ["가", "나"]).hasSuffix("Heard: 주저가 뭐야"), "the question comes last")

print("The end")
check(OwnReading.closing([]).hasPrefix("이제 책을 덮고"), "nothing asked")
check(OwnReading.closing(["주저", "주저", "참주"]).contains("‘주저’, ‘참주’이에요") && OwnReading.closing(["가", "나", "다", "라"]).contains("등 4곳이에요"), "named once, the last three")

print("Pictures")
var session = ReadingSession(startedAt: start)
func due(_ seconds: TimeInterval) -> Bool { session.isDue(at: at(seconds), minutes: 5, mode: .own) }
session.finishedSpeaking(at: at(0))
check(due(0), "the first page at once")
session.beginRound(at: at(1))
check(!due(2), "not while it is being looked at")
_ = session.finishRound(.explained([]), at: at(20))
check(!due(3000), "quiet as long as the page is open")
session.hurry()
check(due(3001), "turned")
session.beginRound(at: at(3002))
_ = session.finishRound(.unreadable, at: at(3010))
check(!due(3012) && due(3015), "blurred: once more after the advice")
session.pause(at: at(3016))
check(!due(3100), "not during a call")

print("Chosen by voice")
for text in ["직접 읽기 시작", "내가 직접 읽을게", "직접 읽을게요", "내가 읽을게", "오늘은 직접 독서 시작"] { check(ReadingPlanner.style(startedBy: text) == .own && ReadingPlanner.asksToStart(text), text) }
check(ReadingPlanner.style(askedBy: "직접 읽기로 바꿔 줘", reading: true) == .own && ReadingPlanner.style(startedBy: "책 읽어 줘") == nil && ReadingPlanner.style(startedBy: "설명만 시작") == .explain, "the other ways stay")
check(ReadingStyle(mode: .own, notes: .between) == .own && ReadingStyle.own.mode == .own && ReadingStyle.own.notes == nil, "kept in Settings")

print(failures == 0 ? "All checks for reading oneself passed" : "\(failures) checks for reading oneself FAILED")
exit(failures == 0 ? 0 : 1)

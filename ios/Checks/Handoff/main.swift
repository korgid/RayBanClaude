import Foundation

// Checks for handing conversations to the Claude app: the real app code (TalkHandoff.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("What counts as \"talk to Claude\"")
for yes in ["클로드랑 대화할래", "클로드와 대화", "클로드 앱 열어 줘", "클로드 불러 줘", "클로드 연결해 줘", "클로드한테 넘겨 줘", "클로드랑 얘기할래", "open Claude", "동구", "동구야", "동구 불러 줘", "동구랑 대화할래", "동구한테 연결해 줘", "동구 켜 줘", "클로드 켜 줘", "동구 좀 불러 줘"] {
    check(TalkHandoff.asksToTalk(yes), "yes: \(yes)")
}
for no in ["", "대화 시작", "대화하자.", "대화할래", "오늘 날씨 어때", "안경 클로드 불러 줘", "대화 종료", "클로드 대화 그만", "클로드가 뭐야", "회의듣기 시작", "집으로 가자", "유튜브 틀어 줘",
           "내일 3시 회의 넣어 줘", "클로드 대화 기록 보여 줘", "클로드랑 대화하지 마", "김 부장님과 대화한 내용 메모해 줘",
           "클로드 시스템 도입 회의를 다음 주에 열어야 한다고 메모해 줘", "대화", "클로드", "김동구 대리랑 대화한 내용", "동구한테 전화 연결해 줘", "민자", "민자야 오늘 날씨 어때", "동구 날씨 어때", "동구로 가자", "동구 맛집 이야기해 줘", "동구청 연결해 줘", "대구 동구", "동구 가는 길 열어 줘"] {
    check(!TalkHandoff.asksToTalk(no), "no: \(no)")
}

for text in ["동구한테 물어봐", "동구에게 물어봐 줘"] { check(TalkHandoff.asksToTalk(text), "yes: \(text)") }
for text in ["동구한테 날씨 물어봐 줘", "엄마한테 물어봐"] { check(!TalkHandoff.asksToTalk(text), "no: \(text)") }
check(TalkHandoff.asksToTalk("듣기 시작"), "yes: the shortcut's own name")
check(!TalkHandoff.asksToTalk("안경으로 듣기 시작"), "no: 안경으로 듣기 시작")
check(TalkHandoff.currentName(stored: nil) == "동구", "fresh install: the user's shortcut")
check(["클로드시작", "듣기시작", "민희"].allSatisfy { TalkHandoff.currentName(stored: $0) == "동구" }, "old defaults follow the new name")
check(TalkHandoff.currentName(stored: "내 대화") == "내 대화", "a name of one's own stays")

check(!TalkHandoff.asksToTalk("동구", answering: true) && TalkHandoff.asksToTalk("동구야", answering: true), "answer to \"어느 구예요?\": the district")
print("This app's own name in front of a command")
for (heard, command) in [("민자야, 오늘 날씨 어때", "오늘 날씨 어때"), ("민자 집으로 가자", "집으로 가자"), ("민자야", ""), ("민자", ""), ("민자.", ""), ("헤이 민자 유튜브 틀어 줘", "유튜브 틀어 줘"),
                         ("민자 고속도로 통행료 알려 줘", "민자 고속도로 통행료 알려 줘"), ("민자도로가 뭐야", "민자도로가 뭐야"), ("김민자 씨한테 가자", "김민자 씨한테 가자"), ("집으로 가자", "집으로 가자")] {
    check(CallNames().withoutOwn(heard) == command, "\(heard) → \(command)")
}

print("The shortcut not renamed yet")
var names = ShortcutTrust()
func pick(_ tried: [String], wanted: String = "동구") -> String? { TalkHandoff.shortcut(wanted: wanted, former: wanted == "동구" ? "듣기시작" : "", tried: tried, trust: names) }
check(pick([]) == "동구", "the new name first")
names.bounced("동구", way: .error)
check(pick(["동구"]) == "듣기시작", "missing: the former name at once")
check(pick([]) == "듣기시작", "next time the former name without a detour")
names.bounced("듣기시작", way: .error)
check(pick(["듣기시작"]) == "동구", "renamed meanwhile: the new name again")
names.bounced("동구", way: .error)
check(pick(["듣기시작", "동구"]) == nil, "neither exists: the Claude app itself, no circle")
check(pick(["내 대화"], wanted: "내 대화") == nil && pick([], wanted: "") == nil, "no former name: nothing else is tried")

print("Names of the user's choice")
let place = CallNames(own: "동구", claude: "은별")
for (heard, command) in [("동구야 집으로 가자", "집으로 가자"), ("동구, 날씨 알려 줘", "날씨 알려 줘"), ("동구", ""), ("동구 날씨 어때", "동구 날씨 어때"), ("동구로 가자", "동구로 가자"), ("동구에서 회사까지", "동구에서 회사까지")] {
    check(place.withoutOwn(heard) == command, "동구: \(heard) → \(command)")
}
check(CallNames(own: "은별").withoutOwn("은별아 집으로 가자") == "집으로 가자" && CallNames(own: "A+").withoutOwn("a+ 집으로 가자") == "집으로 가자", "은별아, and signs in a name")
// Quickly there and back: no mistake of a shortcut that has worked before
var worked = ShortcutTrust()
worked.ledToClaude("동구")
(0..<3).forEach { _ in worked.bounced("동구", way: .listening); worked.bounced("동구", way: .front) }
check(worked.usable("동구"), "quick returns do not count against a shortcut that works")
worked.bounced("동구", way: .error)
check(!worked.usable("동구") && worked.proven.isEmpty, "an error counts, also when it worked before")
var been = TalkHandoff(startedAt: Date(timeIntervalSince1970: 0))
check(!been.ledToClaude(at: Date(timeIntervalSince1970: 20)), "never left the screen: nothing is known")
been.leftScreen = true
check(been.ledToClaude(at: Date(timeIntervalSince1970: 20)) && !been.ledToClaude(at: Date(timeIntervalSince1970: 3)), "over there long enough")

// The way there without the usual pause
["동구 불러 줘", "동구랑 대화할래", "클로드 열어 줘", "클로드 불러 주세요."].forEach { check(TalkHandoff.pause(after: $0) == TalkHandoff.afterCall, "at once: \($0)") }
["동구", "동구야"].forEach { check(TalkHandoff.pause(after: $0) == TalkHandoff.afterName, "soon, more may come: \($0)") }
["동구 날씨", "동구로 가자", "클로드랑 대화", "클로드 앱이 뭐야", "오늘 일정 알려 줘", ""].forEach { check(TalkHandoff.pause(after: $0) == nil, "the usual pause: \($0)") }

for yes in ["은별", "은별아", "은별이 불러 줘", "은별이랑 대화할래", "클로드 불러 줘", "듣기시작"] { check(TalkHandoff.asksToTalk(yes, names: place), "yes: \(yes)") }
for no in ["동구 불러 줘", "동구", "은별빛 카페 열어"] { check(!TalkHandoff.asksToTalk(no, names: place), "no: \(no)") }
check(CallNames(own: " ", claude: "") == CallNames(), "empty: the standard names")
check(CallNames.problem("민자", other: "동구") == nil && CallNames.problem("내 대화", other: "민자") == nil, "allowed")
check(CallNames.problem("자", other: "동구") == .length && CallNames.problem("동 구", other: "동구") == .taken && CallNames.problem("종료", other: "동구") == .command, "refused")
check(CallNames().ownQuoted == "“민자”라고" && CallNames(own: "은별").ownQuoted == "“은별”이라고", "라고, 이라고")
check(CallNames().wakePhrases == [["민자야"], ["민자아"], ["민자", "야"], ["헤이", "민자"]], "called in a meeting")
check(CallNames.shortcutPage("동구 A&B")?.absoluteString == "shortcuts://open-shortcut?name=%EB%8F%99%EA%B5%AC%20A%26B", "link to the shortcut")

print("Claude may open its app only when the user named it")
for yes in ["클로드 앱으로 물어볼래", "공식 클로드 켜 줘", "이건 클로드한테 물어볼게", "클로드랑 이어서 이야기하고 싶어", "동구한테 물어볼게"] { check(TalkHandoff.callsClaude(yes), "yes: \(yes)") }
for no in ["", "오늘 뉴스 알려 줘", "산업안전보건법 제38조가 뭐야", "클로드야 이거 번역해 줘", "동구에 있는 맛집 알려 줘", "앱 하나 추천해 줘", "대화가 안 통해"] { check(!TalkHandoff.callsClaude(no), "no: \(no)") }

print("Meeting listening asked for while it is off")
for yes in ["회의듣기 시작", "회의 듣기", "회의듣기 켜 줘", "회의 들어 줘", "회의 브리핑 시작해"] { check(TalkHandoff.asksForMeeting(yes), "yes: \(yes)") }
for no in ["", "내일 3시 회의 넣어 줘", "회의 들어가기 전에 알려 줘", "회의듣기 기록 보여 줘", "오늘 회의 몇 시야", "회의듣기 종료", "회의실로 안내해 줘"] {
    check(!TalkHandoff.asksForMeeting(no), "no: \(no)")
}

print("Microphone after a function")
check(!TalkHandoff.keepsListening(after: "카카오내비로 안내할게요.", waiting: false, photo: false), "done: let go")
check(!TalkHandoff.keepsListening(after: "", waiting: false, photo: false), "nothing said: let go")
check(TalkHandoff.keepsListening(after: "어떤 재생목록을 재생할까요?", waiting: false, photo: false), "asked back: listen")
check(TalkHandoff.keepsListening(after: "내일 3시 회의예요. 저장할까요?\" ", waiting: false, photo: false), "question before a quote and a blank: listen")
check(TalkHandoff.keepsListening(after: "읽어 드렸어요.", waiting: true, photo: false), "entry or card open: listen")
check(TalkHandoff.keepsListening(after: "소화기예요.", waiting: false, photo: true), "photo: a follow-up is possible")

func next(_ answer: String, waiting: Bool = false, photo: Bool = false, elsewhere: Bool = false, mayListen: Bool = true) -> TalkHandoff.AfterAnswer {
    TalkHandoff.next(after: answer, waiting: waiting, photo: photo, elsewhere: elsewhere, mayListen: mayListen)
}
check(next("내일은 회의가 한 건 있어요.") == .listenQuietly, "done: the next command is waited for")
check(next("저장할까요?") == .listen && next("소화기예요.", photo: true) == .listen, "asked back or photo: listen")
check(next("카카오내비로 안내할게요.", elsewhere: true) == .letGo, "route without listening beside it: let go")
check(next("어디로 갈까요?", elsewhere: true) == .listen, "a question always gets its answer")
check(next("") == .letGo && next("했어요.", mayListen: false) == .letGo, "nothing said, or switched off in Settings: let go")

print("The route's own voice")
for text in ["300미터 앞 우회전입니다", "경로 안내를 시작합니다.", "잠시 후 좌회전하세요", "시속 80킬로미터 과속 단속 구간입니다"] {
    check(TalkHandoff.isRouteVoice(text), "route: \(text)")
}
for text in ["오늘 일정 알려 줘", "카톡으로 도착한다고 보내 줘", "회사로 안내해 줘", "유튜브 틀어 줘", "종료", "절전", "최근 사진 분석해 줘"] {
    check(!TalkHandoff.isRouteVoice(text), "command: \(text)")
}

print("Links")
let link = TalkHandoff.shortcutURL(name: " 클로드시작 ")
let parts = link.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
func value(_ name: String) -> String? { parts?.queryItems?.first { $0.name == name }?.value }
check(link?.scheme == "shortcuts" && link?.host == "x-callback-url" && link?.path == "/run-shortcut", "runs a shortcut")
check(value("name") == "클로드시작", "Korean name arrives unchanged")
check(value("x-error") == "raybanclaude://claude-talk-failed", "an error comes back to this app")
check(value("x-success") == nil, "success must not pull this app back in front")
check(link?.absoluteString.unicodeScalars.allSatisfy { $0.isASCII } == true, "link is plain ASCII")
let odd = TalkHandoff.shortcutURL(name: "A&B=1 #2?+").flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
check(odd?.queryItems?.first { $0.name == "name" }?.value == "A&B=1 #2?+" && odd?.queryItems?.count == 2, "special characters stay in the name")
check(TalkHandoff.shortcutURL(name: "  ") == nil, "no name: no link")
check(URL(string: "raybanclaude://claude-talk-failed?errorMessage=x")?.host == TalkHandoff.failedHost, "error link is recognized")
check(TalkHandoff.appURL()?.absoluteString == "claude://claude.ai/new", "Claude app without a question")
check(TalkHandoff.appLink(question: "  ")?.absoluteString == "https://claude.ai/new", "blank question: plain link")
func written(_ url: URL?) -> String? {
    url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems.flatMap { $0.count == 1 && $0[0].name == "q" ? $0[0].value : nil }
}
for question in ["내일 대구 날씨 어때?", "R&D 세액공제 25%+α = 얼마? #1", "첫 줄\n둘째 줄 😀"] {
    check(written(TalkHandoff.appURL(question: question)) == question, "question arrives unchanged: \(question)")
    check(written(TalkHandoff.appLink(question: question)) == question, "also by web link")
}
let long = TalkHandoff.appURL(question: String(repeating: "가", count: 5_000))
check(written(long)?.count == TalkHandoff.maxQuestionLetters && (long?.absoluteString.count ?? .max) < 14_000, "very long question stays under the limit")

print("Did it lead to Claude?")
let start = Date(timeIntervalSince1970: 1_000)
func later(_ s: TimeInterval) -> Date { start.addingTimeInterval(s) }
var go = TalkHandoff(startedAt: start)
check(!go.isBounce(.front, at: later(1)), "never left the screen: no return")
go.leftScreen = true
check(go.isBounce(.front, at: later(3)), "in front again after 3 s: did not lead to Claude")
check(!go.isBounce(.front, at: later(20)), "back after 20 s: the user came back")
check(go.isBounce(.listening, at: later(4)), "shortcut listens in this app: a circle")
check(!go.isBounce(.listening, at: later(30)), "called after 30 s: a normal call")
check(go.isBounce(.error, at: later(30)), "late error still counts")
check(!go.isBounce(.error, at: later(3_600)), "an hour old: nothing to do with it")
check(!go.isBounce(.listening, at: later(-5)), "clock set back: ignored")

print("Trust in the shortcut")
var trust = ShortcutTrust()
check(trust.usable("클로드시작"), "fresh: used")
trust.bounced("클로드시작", way: .front)
check(trust.usable("클로드시작"), "one quick return: tried again")
trust.bounced("클로드시작", way: .listening)
check(!trust.usable("클로드시작"), "two in a row: skipped")
check(trust.usable("대화 시작"), "another name: used")
trust.bounced("대화 시작", way: .front)
check(trust.usable("대화 시작"), "the count starts anew for another name")
trust.reset()
check(trust.usable("클로드시작"), "after a reset: used again")
trust.bounced("클로드시작", way: .error)
check(!trust.usable("클로드시작"), "an error counts at once")

print(failures == 0 ? "All handoff checks passed" : "\(failures) handoff check(s) FAILED")
exit(failures == 0 ? 0 : 1)

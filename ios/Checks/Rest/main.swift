import Foundation

// Checks for power save, ending, the locked iPhone and other apps' sound: the real app code (LockAndRest.swift).

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("Commands about resting")
for text in ["절전", "절전 모드.", "절전 모드 켜 줘", "앱 종료", "앱 꺼 줘", "이제 쉬어"] { check(RestCommand.command(in: text) == .sleep, "sleep: \(text)") }
for text in ["클로드 종료", "클로드 꺼 줘", "클로드 대화 종료해 줘"] { check(RestCommand.command(in: text) == .endClaude, "end Claude: \(text)") }
for text in ["앱 종료해 주세요", "절전 모드 켜 주세요", "절전할게", "앱 꺼 주세요", "절전 모드로 해 주세요"] { check(RestCommand.command(in: text) == .sleep, "sleep, said politely: \(text)") }
check(RestCommand.command(in: "클로드 종료해 주세요") == .endClaude, "end Claude, said politely")
for text in ["", "절전 모드가 뭐야", "종료", "회의듣기 종료", "클로드랑 대화할래", "절전형 콘센트 설명해 줘", "클로드"] {
    check(RestCommand.command(in: text) == nil, "neither: \(text)")
}

for text in ["앱 종료", "앱 꺼 줘", "앱 종료해 주세요"] { check(RestCommand.endsAll(text), "ends a reading, too: \(text)") }
for text in ["절전", "절전 모드 켜 줘", "이제 쉬어", "클로드 꺼 줘"] { check(!RestCommand.endsAll(text), "keeps the book: \(text)") }

print("Said to Siri while the iPhone may be locked")
for text in ["집으로 가자", "집으로 안내해 줘", "회사까지 길 안내해 줘", "한국댓와일러 길 안내", "걸어서 대구역 가는 길 안내해 줘", "카카오내비로 회사로 안내해 줘",
             "유튜브 연주곡 틀어 줘", "연주곡 재생목록 섞어서 틀어 줘", "최근 사진 분석해 줘", "사진 찍어서 설명해 줘", "회의듣기 시작", "회의듣기"] {
    check(LockedRequest.of(text) == .later, "kept for later: \(text)")
}
check(LockedRequest.of("회의듣기 종료") == .stopMeeting, "the meeting ends at once")
check(LockedRequest.of("회의 끝내 줘") == .stopMeeting, "the meeting ends at once, other words")
check(LockedRequest.of("절전") == .sleep, "power save at once")
check(LockedRequest.of("독서 종료") == .stopReading, "a reading ends at once")
check(LockedRequest.of("독서 시작") == .later, "a reading starts after unlocking")
check(LockedRequest.of("클로드 종료") == .endClaude, "Claude's conversation")
for text in ["실시간 번역 종료", "통역 꺼 줘", "회의듣기 종료해 주세요"] { check(LockedRequest.of(text) == .stopMeeting, "ends at once: \(text)") }
for text in ["실시간 번역 시작", "일본어 번역 시작", "집으로 가는 길 알려 줘", "집에 가자", "집에 데려다줘", "서울역 가자", "회의 시작"] { check(LockedRequest.of(text) == .later, "kept for later, too: \(text)") }
for text in ["길 안내 종료", "길 안내 그만", "회의 끝내는 방법 알려 줘", "회의 언제 끝나", "회의 시작 시간이 언제야"] { check(LockedRequest.of(text) == nil, "nothing to keep: \(text)") }
for text in ["오늘 대구 날씨 어때", "가자지구 소식", "산업안전보건법 제38조가 뭐야", "길 안내 앱 추천해 줘", "유튜브 창업자가 누구야", "사진 잘 찍는 방법", "회의 잘하는 방법 알려 줘",
             "회의가 끝나면 뭐 해야 해?", ""] {
    check(LockedRequest.of(text) == nil, "a question for Claude: \(text)")
}

for text in ["집중 시작", "25분 집중할게", "생각 훈련 시작"] { check(LockedRequest.of(text) == .later, "kept until the iPhone is unlocked: \(text)") }
print("Waiting for the iPhone to be unlocked")
let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
if let defaults = UserDefaults(suiteName: "rest-checks") {
    WaitingRequest(text: "집으로 가자", askedAt: start).save(in: defaults)
    check(WaitingRequest.take(from: defaults, now: at(60))?.text == "집으로 가자", "done after unlocking")
    check(WaitingRequest.take(from: defaults, now: at(61)) == nil, "only once")
    WaitingRequest(text: "집으로 가자", askedAt: start).save(in: defaults)
    check(WaitingRequest.take(from: defaults, now: at(601)) == nil, "not after ten minutes")
    check(WaitingRequest.take(from: defaults, now: at(30)) == nil, "and an old one is gone for good")
}

print("Another app takes the sound during a meeting")
var hold = SoundHold()
check(hold.mayListen(otherSound: false, callInProgress: false, now: start), "nothing taken: listen")
hold.taken(at: start, byCall: false)
check(!hold.mayListen(otherSound: false, callInProgress: false, now: at(10)), "Claude is listening silently: do not take the microphone back")
check(!hold.mayListen(otherSound: true, callInProgress: false, now: at(50)), "Claude is speaking: wait")
check(!hold.mayListen(otherSound: false, callInProgress: false, now: at(100)), "50 s after its last word: still wait")
check(hold.isHeld, "still held")
check(hold.mayListen(otherSound: false, callInProgress: false, now: at(111)), "a minute of silence: listen again")
check(!hold.isHeld, "no longer held")
hold.taken(at: start, byCall: false)
hold.givenBack()
check(hold.mayListen(otherSound: false, callInProgress: false, now: at(1)), "given back by iOS: at once")
hold.taken(at: start, byCall: true)
check(!hold.mayListen(otherSound: false, callInProgress: true, now: at(300)), "a long call: wait")
check(hold.mayListen(otherSound: false, callInProgress: false, now: at(301)), "the call is over: at once")
hold.taken(at: start, byCall: false)
check(!hold.mayListen(otherSound: false, callInProgress: true, now: at(1)), "the call is reported a moment later")
check(hold.mayListen(otherSound: false, callInProgress: false, now: at(20)), "and is over: at once")

print("Music goes on when a function is over")
var back = MusicReturn()
check(!back.isDue(holds: true, busy: true, now: start), "a function runs: keep the sound")
check(!back.isDue(holds: true, busy: false, now: at(2)) && back.isWaiting, "just over: wait a moment")
check(!back.isDue(holds: true, busy: false, now: at(4)), "2 s: a pause inside a function may take that long")
check(back.isDue(holds: true, busy: false, now: at(5)), "3 s: give it back")
check(!back.isWaiting && !back.isDue(holds: false, busy: false, now: at(6)), "given back: nothing more to do")
check(!back.isDue(holds: true, busy: false, now: at(10)) && !back.isDue(holds: true, busy: true, now: at(12)), "the next function begins in the pause")
check(!back.isDue(holds: true, busy: false, now: at(14)), "the time counts from its own end")
check(back.isDue(holds: true, busy: false, now: at(17)), "and then it is given back, too")
check(!back.isDue(holds: false, busy: false, now: at(99)) && !back.isWaiting, "never held: music is left alone")
check(MusicReturn.wait(afterTry: 0) == 0.3 && MusicReturn.wait(afterTry: 3) == 3 && MusicReturn.wait(afterTry: 4) == nil, "busy: four more tries, then no more")

print(failures == 0 ? "All rest checks passed" : "\(failures) rest checks FAILED")
exit(failures == 0 ? 0 : 1)

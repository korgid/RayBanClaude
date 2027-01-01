import Foundation

// Checks for the words that start and end a meeting or a live translation: the real app code (MeetingCommands.swift).
// New wording goes in here first, with its counterexamples: a meeting that ends by itself loses everything that follows.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

print("Ending a meeting")
for text in ["회의듣기 종료", "회의듣기 종료.", "회의 듣기 끝내 줘", "회의듣기 그만", "회의 브리핑 종료해 줘", "미팅 끝", "회의듣기 꺼 줘", "회의 그만 듣기", "회의 그만 들어",
             "이제 회의듣기 좀 종료해 줘", "회의 종료하자", "회의듣기 종료해 주세요", "회의 끝낼게요", "회의 끝냅시다", "회의 마칩시다", "회의를 종료하겠습니다", "회의 이제 그만", "회의 여기서 끝낼게",
             "stop the meeting", "please end the meeting", "stop meeting listening",
             "회의듣기 종류", "회이 듣기 종료", "회의 듣기 종요."] { check(MeetingCommands.asksToStop(text), "ends: \(text)") }
for text in ["회의 끝나고 밥 먹자", "회의 언제 끝나", "회의 끝났어?", "지난 회의 끝에 말한 것", "회의록 꺼내 주세요", "회의 끝까지 들어야 해", "회의 중요", "회의 종류가 많아", "듣기 끝",
             "attend the meeting", "send meeting invites", "weekend meeting", "calendar meeting", "the meeting ended", "회의듣기 시작", "번역 끝났어요", "회의 멈춰 있던 거", "미팅 끝나면 전화해"] {
    check(!MeetingCommands.asksToStop(text), "talk: \(text)")
}

print("Ending a live translation")
for text in ["실시간 번역 종료", "실시간 번역 종료해 줘", "통역 끝", "번역 그만", "번역 꺼 줘", "통역 종료해 주세요", "회의듣기 종료", "실시간 번역 종류", "stop translating", "end the live translation"] {
    check(MeetingCommands.asksToStop(text, interpreting: true), "ends: \(text)")
}
for text in ["번역 끝났어요?", "통역 언제 끝나", "I will attend the meeting", "Friends of the meeting", "We recommend translation", "번역 시작", "이 번역은 끝이 이상해"] {
    check(!MeetingCommands.asksToStop(text, interpreting: true), "talk: \(text)")
}

print("Starting a meeting")
for text in ["회의듣기 시작", "회의듣기 시작해 주세요", "회의 듣기 켜 줘", "회의듣기", "회의 들어 줘", "미팅 시작하자", "회의 시작", "start the meeting"] {
    check(MeetingCommands.asksToStart(text), "starts: \(text)")
}
for text in ["회의 시작 시간이 언제야", "내일 회의 언제 시작해", "회의 몇 시에 시작해", "오늘 회의에 누가 들어와", "회의 시작하기 전에 알려 줘", "회의듣기 어떻게 시작해", "회의록 들어 있는 파일",
             "회의 시작했어?", "회의 들어가야 해", "회의 시작하면 말해 줘", "회의듣기 종료"] {
    check(!MeetingCommands.asksToStart(text), "no command: \(text)")
}

print("Starting a live translation")
for text in ["번역 시작", "일본어 번역 시작", "실시간 번역 시작해 줘", "영어 통역 시작해 주세요", "일본어 통역해 줘", "영어 통역해 주세요", "실시간 번역해 줘", "중국어 통역"] {
    check(MeetingCommands.asksToInterpret(text), "starts: \(text)")
}
for text in ["번역 어떻게 시작해", "이거 번역해 줘", "일본어로 통역해 줘", "이거 일본어로 번역해 줘", "일본어 번역해 줘", "번역 시작 시간", "실시간 번역 종료"] {
    check(!MeetingCommands.asksToInterpret(text), "no command: \(text)")
}

print("The answer to the question for the language")
for (text, language) in [("일본", InterpretLanguage.japanese), ("중국 말이요", .chinese), ("영어로 할게", .english), ("일본 거", .japanese), ("홍콩", .cantonese), ("미국말", .english), ("광둥", .cantonese)] {
    check(InterpretLanguage.answer(in: text) == language, "\(text) = \(language.english)")
}
for text in ["일본 여행 추천해 줘", "중국 주가 어때", "미국 대통령이 누구야", "아니"] { check(InterpretLanguage.answer(in: text) == nil, "something new: \(text)") }

print("Short words of another language")
for text in ["No.", "はい。", "同意", "Yes", "不行"] { check(MeetingCommands.isForeign(text, interpreting: true), "known in a live translation: \(text)") }
check(!MeetingCommands.isForeign("No.") && !MeetingCommands.isForeign("네 OK", interpreting: true) && !MeetingCommands.isForeign("네.", interpreting: true), "in a meeting, or in Korean, nothing is interpreted for them")

print(failures == 0 ? "All meeting word checks passed" : "\(failures) meeting word checks FAILED")
exit(failures == 0 ? 0 : 1)

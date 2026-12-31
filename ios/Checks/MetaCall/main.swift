import Foundation

// Checks for "Hey Meta" said while this app listens: the real app code (MetaCall.swift, OwnVoice.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

do {
    print("Meta is called: this app lets go of the microphone")
    let calls = ["헤이 메타", "헤이메타", "헤이, 메타!", "해이 매타", "에이 메타", "Hey Meta", "hey meta what time is it", "헤이 메타 지금 몇 시야",
                 "헤이 메타야", "음 헤이 메타", "헤이 meta", "헤이 메타 음악 틀어 줘"]
    calls.forEach { check(MetaCall.isHeard(in: $0), $0) }
}

do {
    print("Questions for this app")
    let questions = ["", "메타", "메타 주가 알려 줘", "메타 안경 배터리 얼마나 가", "헤이 메타버스가 뭐야", "메타야", "민자야 날씨 알려 줘", "헤이 클로드",
                     "헤이 민자", "회사로 안내해 줘", "에이 그만", "헤이리 마을로 가자", "metadata 가 뭐야", "베타 버전이 뭐야"]
    questions.forEach { check(!MetaCall.isHeard(in: $0), $0.isEmpty ? "(nothing)" : $0) }
}

do {
    print("The app says it itself")
    var voice = OwnVoice()
    voice.say(["메타를 부르려면 헤이 메타라고 말하면 돼요."])
    check(voice.says(MetaCall.hints[0]), "its own explanation is not the user")
    voice = OwnVoice()
    voice.say(["내일은 맑고 낮 기온은 칠 도예요."])
    check(!voice.says(MetaCall.hints[0]), "during the weather it is the user")
    check(!OwnVoice().says(MetaCall.hints[0]), "nothing was said")
}

print(failures == 0 ? "All checks passed." : "\(failures) checks failed.")
exit(failures == 0 ? 0 : 1)

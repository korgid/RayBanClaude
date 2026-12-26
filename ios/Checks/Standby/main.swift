import Foundation

// Is the app called? Played through with what the recognition writes, piece by piece.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "✓" : "✗ FAILED:") \(what)")
    if !ok { failures += 1 }
}
let start = Date(timeIntervalSince1970: 1_800_000_000)
let names = CallNames(own: "민자", claude: "동구")

/// Texts as they arrive (seconds, whole text so far) → the first verdict that is a call, and the ear
func play(_ steps: [(Double, String)], names: CallNames = names) -> (StandbyCall, [StandbyCall.Verdict]) {
    var ear = StandbyCall(at: start)
    let verdicts = steps.map { ear.hear($0.1, names: names, at: start.addingTimeInterval($0.0)) }
    return (ear, verdicts)
}

print("Called")
check(play([(1, "민자야")]).1 == [.called("")], "“민자야”")
check(play([(1, "민자야,")]).1 == [.called("")], "with a comma")
check(play([(1, "민자야 오늘 날씨 어때?")]).1 == [.called("오늘 날씨 어때")], "with the command behind it")
check(play([(1, "민자야집으로 가자")]).1 == [.called("집으로 가자")], "written together")
check(play([(1, "헤이 민자 집으로 가자")]).1 == [.called("집으로 가자")], "“헤이 민자”")
check(play([(1, "그래서 어제는 말이야 민자야 날씨 알려 줘")]).1 == [.called("날씨 알려 줘")], "in the middle of a long text")
check(play([(1, "민자")]).1 == [.perhaps], "the bare name waits a moment")
check(play([(1, "민자"), (1.3, "민자 집으로")]).1.last == .called("집으로"), "the bare name first, then the command")
check(play([(1, "헤이 메타 몇 시야"), (4, "헤이 메타 몇 시야 민자 집으로 가자")]).1.last == .called("집으로 가자"), "the bare name after a pause")
check(play([(1, "헤이 메타 몇 시야"), (4, "헤이 메타 몇 시야 민자")]).1.last == .perhaps, "the same without a command yet")

print("Not called")
for text in ["안녕하세요", "민자 고속도로 요금이 얼마야", "민자 사업 이야기야", "민자가 그랬어", "민자야말로 최고지", "국민자야", "클로드야 안녕", "헤이 메타 지금 몇 시야",
             "그 도로는 민자 고속도로야", "그때 민자 이모가 왔어", "동구야"] {
    check(play([(1, text)]).1 == [.nothing], "“\(text)”")
}
check(play([(1, "민자"), (1.2, "민자 고속"), (1.4, "민자 고속도로")]).1.dropFirst().allSatisfy { $0 == .nothing }, "the name grows into a toll road")
check(play([(1, "민자"), (1.2, "민자")]).1 == [.perhaps, .nothing], "the same text again is not a second call")
check(play([(1, "")]).1 == [.nothing], "an empty result")

print("The command afterwards")
check(play([(1, "민자야")]).0.command(in: "민자야 집으로 안내해 줘", names: names) == "집으로 안내해 줘", "after “민자야”")
let later = play([(1, "비가 오네"), (4, "비가 오네 민자")]).0
check(later.command(in: "비가 오네 민자 날씨 알려 줘", names: names) == "날씨 알려 줘", "earlier talk is left out")
check(later.command(in: "비가 오네 민자", names: names) == "", "only the name: no command yet")
check(play([(1, "민자")]).0.command(in: "집으로 가자", names: names) == "집으로 가자", "a new text without the name counts whole")

print("Another name")
let other = CallNames(own: "은별", claude: "동구")
check(play([(1, "은별아 날씨 알려 줘")], names: other).1 == [.called("날씨 알려 줘")], "“은별아”")
check(play([(1, "민자야")], names: other).1 == [.nothing], "the old name no longer calls")

print("Switched by voice")
for text in ["대기 켜 줘", "대기 모드 켜줘", "대기 시작"] { check(StandbyCall.wantsStandby(text) == true, "“\(text)”") }
for text in ["대기 꺼 줘", "대기 모드 종료", "대기 그만"] { check(StandbyCall.wantsStandby(text) == false, "“\(text)”") }
for text in ["대기 오염이 심해?", "대기환경보전법 알려 줘", "대기", "대기 시간이 얼마야"] { check(StandbyCall.wantsStandby(text) == nil, "“\(text)” is a question") }

print("Where the microphone may be held")
typealias Device = ListeningPlanner.Device
let (glasses, car, phone, buds) = (Device(id: "g", kind: .glasses), Device(id: "c", kind: .car), Device(id: "p", kind: .phone), Device(id: "b", kind: .headset))
check(StandbyPlace.of(available: [phone, glasses], place: .automatic) == .glasses, "glasses")
check(StandbyPlace.of(available: [phone, glasses, buds], place: .automatic) == .glasses, "glasses beside earphones")
check(StandbyPlace.of(available: [phone, glasses, car], place: .automatic) == .elsewhere, "car: no phone call on its display")
check(StandbyPlace.of(available: [phone, glasses, car], place: .glasses) == .glasses, "car, but the glasses were chosen")
check(StandbyPlace.of(available: [phone, buds], place: .automatic) == .elsewhere, "only earphones")
check(StandbyPlace.of(available: [phone], place: .automatic) == .nothing, "only the iPhone")

print(failures == 0 ? "All standby checks passed" : "\(failures) standby checks FAILED")
exit(failures == 0 ? 0 : 1)

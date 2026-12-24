import Foundation

// Checks for car, glasses and phone calls: the real app code (ListeningPlace.swift), run before every build.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

typealias Device = ListeningPlanner.Device
let glasses = Device(id: "g", kind: .glasses)
let car = Device(id: "c", kind: .car)
let carPlay = Device(id: "cp", kind: .car)
let buds = Device(id: "b", kind: .headset)
let phone = Device(id: "p", kind: .phone)

do {
    print("Which device")
    func target(_ all: [Device], _ current: Device?, _ place: ListeningPlace) -> Device? {
        ListeningPlanner.target(available: all, current: current, place: place)
    }
    for current in [nil, phone, car, glasses] {
        let now = current?.id ?? "nothing"
        check(target([phone, glasses, car], current, .car) == car, "car and glasses, now \(now): the car first")
        check(target([phone, car, glasses], current, .glasses) == glasses, "car and glasses, now \(now), glasses wanted")
        check(target([phone, glasses], current == car ? nil : current, .car) == glasses, "glasses without a car, now \(now)")
    }
    check(target([phone, glasses, car, carPlay], carPlay, .car) == carPlay, "CarPlay and car Bluetooth: no jumping between the two")
    check(target([phone, glasses, buds], buds, .car) == glasses, "glasses before earphones, as before")
    check(target([phone, car], car, .glasses) == car, "glasses wanted but not there: stay on the car")
    check(target([phone, car], phone, .glasses) == car, "glasses wanted but not there: car instead of the iPhone")
    check(target([phone, buds], phone, .car) == buds && target([phone, buds, car], buds, .car) == buds, "earphones without glasses, as before")
    check(target([phone], phone, .glasses) == nil && target([], nil, .car) == nil, "nothing connected: leave it to iOS")
}

do {
    print("Is it a car")
    for name in ["KIA MOTORS", "My Car", "K5", "HYUNDAI", "Genesis", "BMW 12345", "MB Bluetooth", "CAR MULTIMEDIA", "내 차", ""] {
        check(ListeningPlanner.kindOfVoiceDevice(name: name) == .car, "car: “\(name)”")
    }
    for name in ["AirPods Pro", "레오냐의 AirPods", "Galaxy Buds2 Pro", "WH-1000XM5", "Jabra Elite", "Shokz OpenRun"] {
        check(ListeningPlanner.kindOfVoiceDevice(name: name) == .headset, "headset: “\(name)”")
    }
}

do {
    print("Every ride starts with the car")
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func place(_ stored: ListeningPlace?, _ ago: TimeInterval?) -> ListeningPlace {
        ListeningPlanner.place(stored: stored, lastUsed: ago.map { now.addingTimeInterval(-$0) }, now: now)
    }
    check(place(nil, nil) == .car && place(.glasses, nil) == .car, "nothing chosen yet")
    check(place(.glasses, 0) == .glasses && place(.glasses, 59 * 60) == .glasses, "chosen on this ride")
    check(place(.glasses, 60 * 60) == .car && place(.glasses, 86_400) == .car, "chosen on an earlier ride")
    check(place(.glasses, -600) == .car, "clock was set back")
    check(place(.car, 0) == .car, "car chosen")
    check(ListeningPlanner.rideIsOver(available: [phone, glasses]), "glasses there, car gone")
    check(!ListeningPlanner.rideIsOver(available: [phone]) && !ListeningPlanner.rideIsOver(available: [phone, glasses, car]), "list not complete yet, or still in the car")
}

do {
    print("Voice commands")
    for text in ["안경으로 듣기", "안경으로 듣기.", "안경으로 들을게", "안경으로 들을게요", "이제 안경으로 들려줘", "안경으로 바꿔 줘", "소리를 안경으로 바꿔줘",
                 "안경으로 소리 전환해 줘", "안경 듣기", "안경에서 듣고 싶어", "안경으로 다시 들려 줘", "안경으로 듣기 해줘", "안경 스피커로 들려줘",
                 "Listen on the glasses", "switch to glasses"] {
        check(ListeningPlanner.command(in: text) == .glasses, "glasses: \(text)")
    }
    for text in ["차로 듣기", "차로 들을게", "차량으로 듣기", "자동차로 들려줘", "다시 차로 들려 줘", "차 스피커로 들려줘", "소리를 차로 바꿔 줘", "차에서 듣기",
                 "listen on the car", "switch to the car"] {
        check(ListeningPlanner.command(in: text) == .car, "car: \(text)")
    }
    for text in ["", "안경", "안경으로 사진 찍어 줘", "안경이 안 들려", "안경 소리가 왜 안 나와", "차로 가는 길 들려 줘", "차로 바꿔 줘", "차로 얼마나 걸려",
                 "차에서 듣기 좋은 노래 틀어 줘", "안경으로 듣기 좋은 음악 추천해 줘", "안경으로 듣기 말고 차로 듣기", "회의 듣기 시작", "안경으로 듣지 마",
                 "차량 점검 기록 들려줘", "기차로 바꿔 줘", "안경 배터리 알려 줘"] {
        check(ListeningPlanner.command(in: text) == nil, "for Claude: \(text)")
    }
}

do {
    print("Phone calls")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
    func pause() -> CallPause { CallPause(startedAt: start, rest: "나머지", wasListening: false) }

    var declined = pause()
    check(declined.step(callInProgress: false, now: at(0.3)) == .wait, "the call is not reported yet: wait")
    declined.noteCalls(ringingOrActive: true, connected: false)
    check(declined.step(callInProgress: true, now: at(20)) == .wait, "ringing: wait")
    declined.noteCalls(ringingOrActive: false, connected: false)
    check(declined.step(callInProgress: false, now: at(21)) == .resume, "declined: go on")
    check(declined.rest == "나머지", "the rest of the answer is kept")

    var quick = pause()
    quick.noteCalls(ringingOrActive: true, connected: false)
    check(quick.step(callInProgress: false, now: at(0.4)) == .resume, "declined at once: go on")

    var answered = pause()
    answered.noteCalls(ringingOrActive: true, connected: false)
    answered.noteCalls(ringingOrActive: true, connected: true)
    check(answered.step(callInProgress: true, now: at(5)) == .release, "answered: let go")
    answered.noteCalls(ringingOrActive: false, connected: false)
    check(answered.step(callInProgress: false, now: at(9)) == .release, "answered and over: do not start talking again")

    check(pause().step(callInProgress: false, now: at(1.2)) == .release, "no call at all (Siri, another app): let go as before")
    var late = pause()
    late.noteCalls(ringingOrActive: true, connected: false)
    check(late.step(callInProgress: false, now: at(600)) == .release, "ten minutes later nobody waits for the rest")
}

do {
    print("Pauses while speaking")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func said(_ steps: [(TimeInterval, String)], prefix: String = "") -> SpokenCommand {
        var command = SpokenCommand(prefix: prefix, at: start)
        steps.forEach { command.update($0.1, at: start.addingTimeInterval($0.0)) }
        return command
    }
    check(said([(0.2, "내일"), (0.5, "내일 오후"), (2.4, "내일 오후 세 시에")]).text == "내일 오후 세 시에", "pause, the text goes on")
    check(said([(0.2, "내일 오후"), (2.2, "세"), (2.5, "세 시에 회의")]).text == "내일 오후 세 시에 회의", "pause, the recognition starts over")
    check(said([(0.2, "내일"), (2.0, "세 시에"), (4.0, "회의 넣어 줘")]).text == "내일 세 시에 회의 넣어 줘", "starts over twice")
    check(said([(0.2, "산업 안전"), (0.5, "산업안전보건법")]).text == "산업안전보건법", "a correction is not kept twice")
    check(said([(0.2, "네 일"), (0.4, "내일 일정")]).text == "내일 일정", "a quick correction of the first letter")
    check(said([(0.5, "일정 알려 줘"), (2.0, "")]).text == "일정 알려 줘", "an empty final result takes nothing back")
    check(said([(0.5, "세 시에")], prefix: " 내일 ").text == "내일 세 시에", "words from before a restart stay in front")
    check(said([], prefix: "내일").text == "내일" && said([]).text.isEmpty, "nothing more was said")
    check(said([(1, "내일"), (2, "내일")]).quiet(at: start.addingTimeInterval(3)) == 2, "the same text again is no new word")
}

print(failures == 0 ? "All listening checks passed" : "\(failures) listening checks FAILED")
exit(failures == 0 ? 0 : 1)

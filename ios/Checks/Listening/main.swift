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
let speaker = Device(id: "s", kind: .speaker)
let buds = Device(id: "b", kind: .headset)
let phone = Device(id: "p", kind: .phone)

do {
    print("Which device")
    func target(_ all: [Device], _ current: Device?, _ place: ListeningPlace) -> Device? {
        ListeningPlanner.target(available: all, current: current, place: place)
    }
    for current in [nil, phone, car, glasses] {
        let now = current?.id ?? "nothing"
        check(target([phone, glasses, car], current, .automatic) == car, "car and glasses, now \(now): the car first")
        check(target([phone, car, glasses], current, .glasses) == glasses, "car and glasses, now \(now), glasses wanted")
        check(target([phone, glasses], current == car ? nil : current, .automatic) == glasses, "glasses without a car, now \(now)")
        check(target([phone, glasses, car], current, .other) == car, "car and glasses, now \(now), other device wanted")
    }
    for current in [nil, phone, speaker, glasses] {
        let now = current?.id ?? "nothing"
        check(target([phone, glasses, speaker], current, .automatic) == glasses, "speaker and glasses, now \(now): the glasses first")
        check(target([phone, glasses, speaker], current, .other) == speaker, "speaker and glasses, now \(now), speaker wanted")
        check(target([phone, glasses, speaker], current, .glasses) == glasses, "speaker and glasses, now \(now), glasses wanted")
    }
    check(target([phone, glasses, buds], buds, .other) == buds, "earphones wanted")
    check(target([phone, glasses, speaker, car], speaker, .other) == speaker, "two other devices: no jumping between them")
    check(target([phone, glasses, speaker, car], glasses, .other) == car, "two other devices: the car before the speaker")
    check(target([phone, glasses], glasses, .other) == glasses, "other device wanted but gone: glasses")
    check(target([phone, glasses, car, carPlay], carPlay, .automatic) == carPlay, "CarPlay and car Bluetooth: no jumping between the two")
    check(target([phone, glasses, buds], buds, .automatic) == glasses, "glasses before earphones, as before")
    check(target([phone, car], car, .glasses) == car, "glasses wanted but not there: stay on the car")
    check(target([phone, car], phone, .glasses) == car, "glasses wanted but not there: car instead of the iPhone")
    check(target([phone, speaker], phone, .automatic) == speaker, "only a speaker: speaker")
    check(target([phone, buds], phone, .automatic) == buds && target([phone, buds, car], buds, .automatic) == buds, "earphones without glasses, as before")
    check(target([phone], phone, .glasses) == nil && target([phone], phone, .other) == nil && target([], nil, .automatic) == nil, "nothing connected: leave it to iOS")
}

do {
    print("What the button shows")
    func shown(_ place: ListeningPlace, _ all: [Device]) -> ListeningPlace { ListeningPlanner.shown(place: place, available: all) }
    check(shown(.automatic, [phone, glasses]) == .glasses && shown(.automatic, []) == .glasses, "nothing chosen, no car: glasses")
    check(shown(.automatic, [phone, speaker]) == .other, "nothing chosen, no glasses: the other device")
    check(shown(.automatic, [phone, glasses, speaker]) == .glasses, "nothing chosen, speaker connected: glasses")
    check(shown(.automatic, [phone, glasses, car]) == .other, "nothing chosen, in the car: other device")
    check(shown(.glasses, [phone, glasses, car]) == .glasses && shown(.other, [phone, glasses, speaker]) == .other, "chosen: the choice")
}

do {
    print("Is it a car")
    for name in ["KIA MOTORS", "My Car", "K5", "HYUNDAI", "Genesis", "BMW 12345", "MB Bluetooth", "CAR MULTIMEDIA", "내 차", ""] {
        check(ListeningPlanner.kindOfVoiceDevice(name: name) == .car, "car: “\(name)”")
    }
    for name in ["JBL Flip 6", "Marshall Emberton II", "Bose SoundLink Mini", "Bluetooth Speaker", "Beats Pill", "Soundcore 3", "Soundcore Mini", "거실 스피커", "SRS-XB13", "브리츠 BZ"] {
        check(ListeningPlanner.kindOfVoiceDevice(name: name) == .speaker, "speaker: “\(name)”")
    }
    for name in ["Bose QC45", "AirPods Pro", "레오냐의 AirPods", "Galaxy Buds2 Pro", "WH-1000XM5", "Jabra Elite", "LG-TONE-FP9", "AirDots S", "EarFun Air", "Nothing Ear (a)", "MOMENTUM 4", "soundcore Liberty 4", "Shokz OpenRun"] {
        check(ListeningPlanner.kindOfVoiceDevice(name: name) == .headset, "headset: “\(name)”")
    }
}

do {
    print("How long a choice counts")
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func place(_ stored: ListeningPlace?, _ ago: TimeInterval?) -> ListeningPlace {
        ListeningPlanner.place(stored: stored, lastUsed: ago.map { now.addingTimeInterval(-$0) }, now: now)
    }
    check(place(nil, nil) == .automatic && place(.glasses, nil) == .automatic, "nothing chosen yet")
    for choice in [ListeningPlace.glasses, .other] {
        check(place(choice, 0) == choice && place(choice, 59 * 60) == choice, "just used: \(choice)")
        check(place(choice, 60 * 60) == .automatic && place(choice, 86_400) == .automatic, "an hour or a day unused: \(choice) is over")
        check(place(choice, -600) == .automatic, "clock was set back: \(choice) is over")
    }
    check(ListeningPlace(rawValue: "car") == nil, "a choice stored by an older version counts as none")
    check(ListeningPlanner.choiceIsOver(available: [phone, glasses]), "glasses there, the other device gone")
    check(!ListeningPlanner.choiceIsOver(available: [phone]) && !ListeningPlanner.choiceIsOver(available: [phone, glasses, car])
          && !ListeningPlanner.choiceIsOver(available: [phone, glasses, speaker]), "list not complete yet, or the other device still there")
}

do {
    print("Voice commands")
    for text in ["안경으로 듣기", "안경으로 듣기.", "안경으로 들을게", "안경으로 들을게요", "이제 안경으로 들려줘", "안경으로 바꿔 줘", "소리를 안경으로 바꿔줘",
                 "안경으로 소리 전환해 줘", "안경 듣기", "안경에서 듣고 싶어", "안경으로 다시 들려 줘", "안경으로 듣기 해줘", "안경 스피커로 들려줘", "안경으로 해 줘", "소리 안경으로",
                 "Listen on the glasses", "switch to glasses"] {
        check(ListeningPlanner.command(in: text) == .glasses, "glasses: \(text)")
    }
    for text in ["차로 듣기", "차로 들을게", "차량으로 듣기", "자동차로 들려줘", "다시 차로 들려 줘", "차 스피커로 들려줘", "소리를 차로 바꿔 줘", "차에서 듣기",
                 "listen on the car", "switch to the car",
                 "블루투스로 듣기", "블루투스로 바꿔 줘", "다른 블루투스로 전환해 줘", "블루투스 스피커로 듣기", "스피커로 바꿔 줘", "스피커로 들려줘", "다른 기기로 들을게",
                 "이어폰으로 듣기", "소리를 스피커로 돌려줘", "스피커로 해 줘", "소리를 블루투스로", "listen on the speaker", "switch to bluetooth"] {
        check(ListeningPlanner.command(in: text) == .other, "other device: \(text)")
    }
    for text in ["", "안경", "안경으로 사진 찍어 줘", "안경이 안 들려", "안경 소리가 왜 안 나와", "차로 가는 길 들려 줘", "차로 바꿔 줘", "차로 얼마나 걸려",
                 "차에서 듣기 좋은 노래 틀어 줘", "안경으로 듣기 좋은 음악 추천해 줘", "안경으로 듣기 말고 차로 듣기", "회의 듣기 시작", "안경으로 듣지 마",
                 "차량 점검 기록 들려줘", "기차로 바꿔 줘", "안경 배터리 알려 줘", "블루투스", "블루투스 꺼 줘", "안경 해 줘", "안경으로 해 봤어", "스피커 추천해 줘",
                 "블루투스 스피커 어떤 게 좋아", "이어폰으로 듣기 좋은 노래"] {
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

do {
    print("Waiting for the first word")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
    check(ListeningWait.standard == 20 && ListeningWait.choices == [10, 20, 30], "20 seconds, or 10 or 30")
    check(ListeningWait.offered(nil) == 20 && ListeningWait.offered(60) == 20 && ListeningWait.offered(30) == 30, "stored values")
    var wait = ListeningWait(20, at: start)
    // The recognition gives up every three seconds: the wait goes on until its time is up
    check([3, 6, 9, 12, 15, 18, 19].allSatisfy { wait.goesOn(at: at($0)) } && !wait.goesOn(at: at(20)), "a recognition that gives up does not end it")
    check(wait.waited(at: at(6)) == 6 && wait.left(at: at(6)) == 14, "waited and left")
    wait.restart(at: at(3))
    check(wait.goesOn(at: at(22)) && !wait.goesOn(at: at(23)), "glasses connected after 3 s: the full time from there")
    wait.moved(at: at(5))
    check(wait.left(at: at(5)) == 18, "sound moved early: nothing changes")
    wait.moved(at: at(22))
    check(wait.left(at: at(22)) == ListeningWait.afterMove, "sound moved at the end: a little longer")
}

do {
    print("Sound gone for a moment while listening (Siri closing)")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
    var siri = CallPause(startedAt: start, rest: "", wasListening: true)
    check(siri.step(callInProgress: false, now: at(2)) == .wait, "not back yet: wait")
    siri.noteSoundBack()
    check(siri.step(callInProgress: false, now: at(2.3)) == .resume, "back: go on listening")
    check(CallPause(startedAt: start, rest: "", wasListening: true).step(callInProgress: false, now: at(7)) == .release, "not back: another app has it")
    var speaking = CallPause(startedAt: start, rest: "나머지", wasListening: false)
    speaking.noteSoundBack()
    check(speaking.step(callInProgress: false, now: at(1.2)) == .release, "an answer never goes on into another app")
    var inBook = CallPause(startedAt: start, rest: "나머지", wasListening: false, readsBook: true)
    check(inBook.step(callInProgress: false, now: at(2)) == .wait, "an answer during a book: a message's alert is waited for")
    inBook.noteSoundBack()
    check(inBook.step(callInProgress: false, now: at(2.3)) == .resume, "and the answer goes on")
    var call = CallPause(startedAt: start, rest: "", wasListening: true)
    call.noteCalls(ringingOrActive: true, connected: true)
    call.noteSoundBack()
    check(call.step(callInProgress: false, now: at(3)) == .release, "an answered call stays the end")
}

do {
    print("Music sound during a reading: on the ears or out loud")
    for name in ["AirPods Pro", "Galaxy Buds2", "QCY T13", "WF-1000XM5", "LG-TONE", "Air Pro 3"] { check(ListeningPlanner.isOnEars(name: name, isGlasses: false, isLoud: false), name) }
    check(ListeningPlanner.isOnEars(name: "My Shades", isGlasses: true, isLoud: false), "the glasses, whatever they are called")
    for name in ["JBL Flip 6", "KIA MOTORS", "Hyundai", "My Car", "거실 스피커"] { check(!ListeningPlanner.isOnEars(name: name, isGlasses: false, isLoud: false), name) }
    check(!ListeningPlanner.isOnEars(name: "K5", isGlasses: false, isLoud: true), "an unknown name through which the app has heard itself")
}

print(failures == 0 ? "All listening checks passed" : "\(failures) listening checks FAILED")
exit(failures == 0 ? 0 : 1)

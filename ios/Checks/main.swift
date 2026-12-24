import Foundation
#if canImport(AVFoundation)
import AVFoundation
import Speech
#endif

// Checks for the meeting listening, run by the build before the app is compiled:
//   swiftc RayBanClaude/Services/MeetingSegmenter.swift RayBanClaude/Services/RecognitionSink.swift \
//          RayBanClaude/Services/MeetingCommands.swift RayBanClaude/Services/MeetingRecovery.swift \
//          RayBanClaude/Services/MeetingVocabulary.swift Checks/main.swift
// They replay what a speech recognizer delivers (growing text that is rewritten again and again) and make sure
// that every word is handed over once, whole, and that the recording between two recognitions is not lost.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

enum Step {
    case text(String)
    case pause
    case end
}

/// The text as a recognizer delivers it: a few characters more each time
func grow(_ text: String, step: Int = 3) -> [Step] {
    let chars = Array(text)
    return stride(from: step, to: chars.count + step, by: step).map { .text(String(chars.prefix($0))) }
}

func run(_ steps: [Step]) -> [String] {
    var segmenter = MeetingSegmenter()
    return steps.flatMap { step -> [String] in
        switch step {
        case .text(let text): return segmenter.update(text)
        case .pause: return segmenter.pause()
        case .end: return segmenter.finish()
        }
    }
}

func letters(_ text: String) -> String {
    text.filter { $0.isLetter || $0.isNumber }
}

func show(_ name: String, _ pieces: [String]) {
    print(name)
    pieces.forEach { print("     | \($0)") }
}

// 1. Reported on the device: "최고의" → "고의 2년". The recognizer rewrote "이 년" as "2년" after a pause.
do {
    let before = "이 제품은 업계 최고의 이 년 보증을 제공합니다 그리고 가격도"
    let after = "이 제품은 업계 최고의 2년 보증을 제공합니다. 그리고 가격도 저렴합니다. 다음"
    let pieces = run(grow(before) + [.pause] + Array(grow(after).dropFirst(before.count / 3)) + [.end])
    show("Rewritten number", pieces)
    check(!pieces.contains { $0.hasPrefix("고의") || $0.hasPrefix("의 ") }, "no piece starts inside a word")
    check(pieces.joined(separator: " ").contains("저렴합니다"), "what follows is handed over")
    check(!pieces.dropFirst().contains { $0.contains("보증") }, "nothing is handed over twice")
}

// 2. Reported on the device: pieces like "김", "반", "킬", "요"
do {
    let pieces = run([.text("김"), .pause, .text("김 반"), .pause, .text("김 반 킬"), .pause, .text("김 반 킬 요"), .pause, .end])
    show("Single syllables at pauses", pieces)
    check(pieces == ["김 반 킬 요"], "syllables wait and go out together")
}

// 3. Reported on the device: speech missing. The recognizer starts its text over after a pause.
do {
    let pieces = run(grow("오늘 회의는 작업환경측정 결과부터") + grow("김 대리가 반기 보고를 하겠습니다 이상입니다") + [.end])
    show("Text starts over", pieces)
    check(pieces.first == "오늘 회의는 작업환경측정 결과부터", "the text before the restart is kept")
    check(letters(pieces.joined()) == letters("오늘 회의는 작업환경측정 결과부터김 대리가 반기 보고를 하겠습니다 이상입니다"), "nothing lost, nothing twice")
}

// 4. Korean without punctuation: sentence by sentence, and no cut after 필요 / 중요
do {
    let said = "톨루엔 노출기준은 오십 피피엠입니다 작년 측정에서는 삼십 피피엠이 나왔고요 올해는 환기 설비를 바꿔서 더 낮아질 것으로 봅니다 다음 안건은 위험성평가 일정인데 필요 자료는 중요 항목만 정리해서"
    let pieces = run(grow(said, step: 4) + [.pause, .end])
    show("No punctuation", pieces)
    check(letters(pieces.joined()) == letters(said), "nothing lost, nothing twice")
    check(pieces.first == "톨루엔 노출기준은 오십 피피엠입니다", "first sentence goes out on its own")
    check(!pieces.contains { $0.hasSuffix("필요") || $0.hasSuffix("중요") }, "no cut after 필요 or 중요")
}

// 5. The last word is revised after it was handed over at a pause
do {
    let pieces = run([.text("안전보건 교육은 분기마다 여섯 시간"), .pause, .text("안전보건 교육은 분기마다 6시간"),
                      .text("안전보건 교육은 분기마다 6시간 이상 해야 합니다 맞죠"), .end])
    show("Last word revised", pieces)
    check(pieces.count == 2 && pieces.last == "이상 해야 합니다 맞죠", "goes on with the next whole word")
}

// 6. Spacing and punctuation change in the part that was handed over
do {
    let pieces = run([.text("화관법 상 유해화학물질 영업허가는 환경부 장관에게 받습니다 그리고"),
                      .text("화관법상 유해 화학물질 영업 허가는 환경부 장관에게 받습니다. 그리고 변경 허가도 있습니다."), .end])
    show("Spacing changed", pieces)
    check(pieces.count == 2 && pieces.last == "그리고 변경 허가도 있습니다.", "second piece is clean")
}

// 7. Many random meetings: several recognitions each, pauses anywhere
do {
    let words = "산업안전보건법 제이십구조 에 따라 근로자 안전보건교육 을 실시해야 합니다 그리고 관리감독자 는 연간 열여섯 시간 이상 받아야 해요 맞습니까 네 그렇습니다 다음 은 폐기물 처리 계획 입니다".split(separator: " ").map(String.init)
    var seed: UInt64 = 20261223
    func next(_ below: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int((seed >> 33) % UInt64(below))
    }
    var said = 0, lost = 0, twice = 0, short = 0
    (0..<500).forEach { _ in
        var segmenter = MeetingSegmenter()
        var pieces: [String] = []
        var spoken = ""
        (0...next(4)).forEach { _ in
            let sentence = (0...next(40)).map { _ in words[next(words.count)] }
            spoken += sentence.joined()
            sentence.indices.forEach { index in
                pieces += segmenter.update(sentence[...index].joined(separator: " "))
                if next(10) == 0 { pieces += segmenter.pause() }
            }
            pieces += segmenter.finish()
        }
        let got = letters(pieces.joined()).count
        said += spoken.count
        lost += max(0, spoken.count - got)
        twice += max(0, got - spoken.count)
        short += pieces.filter { letters($0).count < 2 }.count
    }
    print("Random meetings: \(said) letters said, \(lost) lost, \(twice) handed over twice, \(short) one-syllable pieces")
    check(lost * 500 < said, "fewer than 0.2 % of the letters lost (single syllables at the very end)")
    check(twice == 0, "nothing handed over twice")
    check(short == 0, "no one-syllable pieces")
}

#if canImport(AVFoundation)
// 8. The recording between two recognitions
do {
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    func buffer(seconds: Double) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(seconds * 48_000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        return buffer
    }
    print("Recording between recognitions")
    let sink = RecognitionSink()
    (0..<30).forEach { _ in sink.append(buffer(seconds: 0.1)) }
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    check(sink.counters.replayed == 0, "outside a meeting nothing is kept")

    sink.set(nil)
    sink.setHolding(true)
    sink.resetCounters()
    (0..<30).forEach { _ in sink.append(buffer(seconds: 0.1)) }
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    check(abs(sink.counters.replayed - 3) < 0.01 && sink.counters.lost == 0, "3 s between two recognitions reach the next one")

    sink.set(nil)
    (0..<300).forEach { _ in sink.append(buffer(seconds: 0.1)) }
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    // One buffer (0.1 s) more or less, depending on how the seconds add up
    let afterGap = sink.counters
    check(abs(afterGap.replayed - 23) < 0.15 && abs(afterGap.lost - 10) < 0.15, "a 30 s gap keeps the last 20 s")

    sink.set(nil)
    (0..<20).forEach { _ in sink.append(buffer(seconds: 0.1)) }
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: false)
    check(sink.counters.replayed == afterGap.replayed, "a command does not get the meeting's recording")
    check((sink.secondsSinceLastBuffer ?? 99) < 5 && sink.loudestLevel != nil, "the sink knows when the microphone delivered last, and how loud")
}

// 8b. A deaf recognition: what it received without a word goes to the next one
do {
    let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    func buffer(seconds: Double, level: Float) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(seconds * 48_000)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        (0..<Int(frames)).forEach { buffer.floatChannelData![0][$0] = level }
        return buffer
    }
    print("A recognition that hears sound and returns no words")
    let sink = RecognitionSink()
    sink.setHolding(true)
    sink.resetCounters()
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    (0..<50).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.001)) }
    check(sink.loudUnansweredSeconds == 0, "a quiet room is not counted as talk")
    (0..<90).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.4)) }
    check(abs(sink.loudUnansweredSeconds - 9) < 0.15, "9 s of talk without a word are counted")
    sink.heardText()
    check(sink.loudUnansweredSeconds == 0, "a word clears the count")
    (0..<100).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.4)) }
    sink.keepUnanswered()
    sink.set(nil)
    (0..<5).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.4)) }
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    check(abs(sink.counters.replayed - 10.5) < 0.15, "the next recognition gets what the deaf one received (\(sink.counters.replayed) s)")
    (0..<300).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.4)) }
    sink.keepUnanswered()
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true)
    check(abs(sink.counters.replayed - 25.5) < 0.3, "at most the last 15 s are given again (\(sink.counters.replayed) s)")
    sink.setHolding(false)
    sink.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: false)
    (0..<100).forEach { _ in sink.append(buffer(seconds: 0.1, level: 0.4)) }
    check(sink.loudUnansweredSeconds == 0, "outside a meeting nothing is counted or kept")

    // The transcriber for long speech gets the sound instead of a recognition – unless a command is being heard
    let other = RecognitionSink()
    other.setHolding(true)
    other.resetCounters()
    var fed = 0.0
    (0..<20).forEach { _ in other.append(buffer(seconds: 0.1, level: 0.4)) }
    other.setConsumer({ fed += Double($0.frameLength) / 48_000 }, replayHeld: true)
    (0..<30).forEach { _ in other.append(buffer(seconds: 0.1, level: 0.4)) }
    check(abs(fed - 5) < 0.15 && abs(other.loudUnansweredSeconds - 3) < 0.15, "the transcriber gets the kept 2 s and the 3 s that follow (\(fed) s)")
    other.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: false)
    (0..<10).forEach { _ in other.append(buffer(seconds: 0.1, level: 0.4)) }
    check(abs(fed - 5) < 0.15, "while a command is heard, nothing goes to the transcriber")
    other.set(nil)
    other.setConsumer(nil)
    (0..<10).forEach { _ in other.append(buffer(seconds: 0.1, level: 0.4)) }
    other.setConsumer({ fed += Double($0.frameLength) / 48_000 }, replayHeld: true)
    check(abs(fed - 6) < 0.15, "what was said while it was detached reaches it afterwards (\(fed) s)")
}

#endif

// 9. Only clear words end a meeting – the room is full of other voices
do {
    print("Ending a meeting by voice")
    let stops = ["회의듣기 종료", "회의 듣기 끝내 줘", "회의듣기 그만", "회의 브리핑 종료해 줘", "미팅 끝", "stop the meeting", "회의듣기 꺼 줘"]
    let talk = ["", "기 종료.", "종료", "그만해", "거 아니에요 이거", "근데 애견 수준이야 최고의", "지금 듣고 있어?", "ppm이 뭐야",
                "각종 언론사의 방송을 돌면서 똑같은 얘기를 재생산 하고 있는", "오늘 회의는 여기서 끝내고 다음 주에 다시 모여서 세부 일정을 정하기로 하겠습니다",
                "회의 시작", "이 안건은 언제 종료되나요 그러니까 계약 말입니다 회의 때 말한"]
    check(stops.allSatisfy(MeetingCommands.asksToStop), "clear commands end it: \(stops.filter { !MeetingCommands.asksToStop($0) })")
    check(!talk.contains(where: MeetingCommands.asksToStop), "other talk does not: \(talk.filter(MeetingCommands.asksToStop))")
}

// 10. A hostile recognizer: it shortens its text, corrects words anywhere, glues words together and starts over,
// in any order. Every word it writes is unique, so each one can be followed. The app must never stop (an index
// outside the text ends it at once – this happened), and words must neither vanish nor come twice.
do {
    var seed: UInt64 = 7
    func next(_ below: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int((seed >> 33) % UInt64(max(1, below)))
    }
    let stems = ["산업안전보건법", "에", "따라", "근로자", "교육을", "실시해야", "합니다", "그리고", "는", "연간", "받아야", "해요", "네", "다음", "입니다", "ppm", "요", "김", "최고의", "봅니다."]
    var counter = 0
    func word() -> String { counter += 1; return "\(stems[next(stems.count)])\(counter)" }
    func ids(_ text: String) -> [Int] { text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) } }
    var twice = 0, lost = 0, followed = 0, short = 0, longest = 0
    (0..<20_000).forEach { _ in
        var segmenter = MeetingSegmenter()
        var current: [String] = []
        var out: [String] = []
        var expected = Set<Int>()
        var changed = Set<Int>()
        func feed() { out += segmenter.update(current.joined(separator: " ")) }
        (0..<(5 + next(80))).forEach { _ in
            switch next(24) {
            case 0: out += segmenter.pause()
            case 1:
                expected.formUnion(current.flatMap(ids))
                out += segmenter.finish()
                current = []
            case 2:
                guard !current.isEmpty else { return }
                let count = min(current.count, 1 + next(3))
                changed.formUnion(current.suffix(count).flatMap(ids))
                current.removeLast(count)
                feed()
            case 3:
                guard !current.isEmpty else { return }
                let index = next(current.count)
                changed.formUnion(ids(current[index]))
                current[index] = word()
                changed.formUnion(ids(current[index]))
                feed()
            case 4:
                expected.formUnion(current.flatMap(ids))
                current = [word()]
                feed()
            case 5:
                guard current.count > 1 else { return }
                let index = next(current.count - 1)
                changed.formUnion(ids(current[index]) + ids(current[index + 1]))
                current[index] += current[index + 1]
                current.remove(at: index + 1)
                feed()
            case 6:
                out += segmenter.update("")
            default:
                current.append(word())
                feed()
            }
        }
        expected.formUnion(current.flatMap(ids))
        out += segmenter.finish()
        var seen: [Int: Int] = [:]
        out.flatMap(ids).forEach { seen[$0, default: 0] += 1 }
        let unchanged = expected.subtracting(changed)
        twice += seen.filter { $0.value > 1 && !changed.contains($0.key) }.count
        lost += unchanged.filter { seen[$0] == nil }.count
        followed += unchanged.count
        short += out.filter { letters($0).count < 2 }.count
        longest = max(longest, out.map(\.count).max() ?? 0)
    }
    print("Hostile recognizer: \(followed) words followed, \(lost) lost, \(twice) twice, \(short) one-syllable pieces, longest piece \(longest) characters")
    check(true, "20,000 hostile meetings without the app stopping")
    check(lost * 200 < followed, "fewer than 0.5 % of the words lost")
    check(twice * 500 < followed, "fewer than 0.2 % of the words handed over twice")
    check(short == 0 && longest <= 80, "no one-syllable pieces, no piece longer than 80 characters")
}

// 11. The app's own whisper, heard back by the microphone, is not the meeting
do {
    print("Own whisper heard back")
    let whispers = ["ppm. 백만 분의 일을 나타내는 농도 단위예요.", "틀립니다. 관리감독자 정기교육은 연간 16시간 이상이에요."]
    check(MeetingCommands.isEcho("백만 분의 일을 나타내는 농도 단위예요", of: whispers), "the whisper itself")
    check(MeetingCommands.isEcho("백만 분에 일을 나타내는 농도 단위에요", of: whispers), "the whisper with recognition slips")
    check(MeetingCommands.isEcho("관리감독자 정기교육은 연간 16시간", of: whispers), "a part of the whisper")
    check(!MeetingCommands.isEcho("그럼 톨루엔 농도는 얼마나 나왔습니까", of: whispers), "what the room says next is kept")
    check(!MeetingCommands.isEcho("관리감독자 교육은 누가 준비합니까", of: whispers), "a sentence on the same topic is kept")
    check(!MeetingCommands.isEcho("네", of: whispers) && !MeetingCommands.isEcho("단위", of: whispers), "short words are kept")
    check(!MeetingCommands.isEcho("백만 분의 일을 나타내는 농도 단위예요", of: []), "nothing whispered, nothing dropped")
    check(abs(MeetingCommands.speakingTime("틀립니다. 관리감독자 정기교육은 연간 16시간 이상이에요.") - 4.8) < 1.5, "a one-sentence whisper takes about five seconds")
}

// 12. Reported on the device (24 Dec): a minute of loud talk, and the recognition returned neither a word nor an
// error. The app must notice by itself, try the plain settings, then a fresh recording, and tell the user.
do {
    print("Sound comes in, no words come out")
    var recovery = MeetingRecovery()
    check(recovery.check(loudSeconds: 0, secondsSinceResult: 20) == .wait, "a quiet room for 20 s: wait")
    check(recovery.check(loudSeconds: 2, secondsSinceResult: 26) == .restart && !recovery.plain, "nothing at all for 26 s: fresh recognition, same settings")
    check(recovery.check(loudSeconds: 7, secondsSinceResult: 7) == .wait, "7 s of talk without a word: still waiting")
    check(recovery.check(loudSeconds: 8.5, secondsSinceResult: 9) == .restartPlain && recovery.plain, "8 s of talk without a word: plain settings")
    check(recovery.check(loudSeconds: 10, secondsSinceResult: 10) == .wait, "the next step waits longer")
    check(recovery.check(loudSeconds: 16, secondsSinceResult: 16) == .rebuild, "still deaf: the recording is set up again")
    check(!recovery.isDeaf, "the user is not told yet")
    check(recovery.check(loudSeconds: 20, secondsSinceResult: 26) == .restart && recovery.isDeaf, "no report at all for 26 s, with talk: deaf again, the user is told")
    check(recovery.check(loudSeconds: 59, secondsSinceResult: 20) == .wait && recovery.check(loudSeconds: 60, secondsSinceResult: 20) == .restart,
          "after that a fresh recognition once a minute at most")
    check(recovery.patience == MeetingRecovery.maxPatience, "the waiting time stops growing")
    recovery.heardText()
    check(!recovery.isDeaf && recovery.plain && recovery.patience == MeetingRecovery.firstPatience, "a word ends the alarm; the plain settings stay")
    // The test of 24 Dec, replayed: checks every 5 s, talk all the time, never a word
    var replay = MeetingRecovery()
    var loud = 0.0
    var steps: [(Int, MeetingRecovery.Step)] = []
    stride(from: 5, through: 65, by: 5).forEach { second in
        loud += 5
        let step = replay.check(loudSeconds: loud, secondsSinceResult: loud)
        if step != .wait {
            steps.append((second, step))
            loud = 0
        }
    }
    print("     | \(steps.map { "\($0.0) s: \($0.1)" }.joined(separator: ", "))")
    check(steps.first?.0 == 10 && steps.first?.1 == .restartPlain, "in that test the plain settings would have started after 10 s")
    check(replay.isDeaf, "and within the minute the user would have been told")
}

// 12b. The transcriber for long speech reports a phrase while it is spoken and once when it is complete
do {
    print("Phrases of the long-speech transcriber")
    let start = Date()
    func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }
    // As the app does it: every report goes through the gate and then into the cutter; a complete phrase ends it
    var gate = PhraseGate()
    var segmenter = MeetingSegmenter()
    var out: [String] = []
    func report(_ text: String, final: Bool, listening: Bool = true, second: Double) {
        guard gate.admit(isFinal: final, listening: listening, now: at(second)) else { return }
        out += segmenter.update(text)
        if final { out += segmenter.finish() }
    }
    func interrupt(second: Double) {
        out += segmenter.finish()
        gate.interrupted(now: at(second))
    }
    let first = "사람의 심장은 두 개의 심방과 두 개의 심실로 구성되어 있습니다"
    grow(first).forEach { if case .text(let text) = $0 { report(text, final: false, second: 1) } }
    report(first + ".", final: true, second: 2)
    let second = "심방은 혈액이 들어오는 곳으로 정맥과 연결되어 있습니다"
    grow(second).forEach { if case .text(let text) = $0 { report(text, final: false, second: 3) } }
    report(second, final: true, second: 4)
    show("Two phrases", out)
    check(letters(out.joined()) == letters(first + second), "every word once, nothing twice")

    // A command in the middle of a phrase: the app hands over what it has; the rest of the phrase stays out
    out = []
    report("다음 안건은 위험성평가", final: false, second: 10)
    interrupt(second: 10.5)
    let handed = out
    report("다음 안건은 위험성평가 일정", final: false, listening: false, second: 11)
    report("다음 안건은 위험성평가 일정입니다", final: false, second: 12)
    report("다음 안건은 위험성평가 일정입니다.", final: true, second: 13)
    check(out == handed, "after an interruption the same phrase is not handed over again")
    report("그리고 교육 일정도 정해야 합니다", final: true, second: 15)
    check(out.last == "그리고 교육 일정도 정해야 합니다", "the next phrase is heard again")

    // A phrase that never completes must not silence the meeting
    out = []
    report("회의를 계속", final: false, second: 20)
    interrupt(second: 20.5)
    report("회의를 계속 진행하면서", final: false, second: 22)
    check(out == ["회의를 계속"], "shortly after the interruption: left out")
    report("회의를 계속 진행하면서 다음 안건으로 넘어가겠습니다", final: false, second: 30)
    out += segmenter.finish()
    check(out.joined().contains("넘어가겠습니다"), "after \(Int(PhraseGate.maxDropSeconds)) s the reports count again")

    // No phrase open at the interruption (a fresh start in silence): nothing is left out
    var quiet = PhraseGate()
    quiet.interrupted(now: at(40))
    check(quiet.admit(isFinal: false, listening: true, now: at(41)), "an interruption between phrases drops nothing")
}

// 13. Apple: "Limit the total number of phrases to no more than 100." The app had 113.
do {
    print("Hint words for the recognition")
    let wake = (1...12).map { "wake \($0)" }
    let hints = MeetingVocabulary.hints(with: wake)
    check(hints.count <= MeetingVocabulary.maxHints, "at most \(MeetingVocabulary.maxHints) phrases (\(hints.count))")
    check(Array(hints.prefix(wake.count)) == wake, "the wake words are never cut")
    check(MeetingVocabulary.hints(with: (1...150).map { "w\($0)" }).count == MeetingVocabulary.maxHints, "also with too many wake words")
    check(Set(MeetingVocabulary.terms).count == MeetingVocabulary.terms.count, "no term twice")
}

// 14. The test of 24 Dec: a lecture in written style ("… 있다", "… 막는다"), no punctuation
do {
    let lecture = "자 이번 수업은 심장의 구조와 혈액순환에 대해 알아보자 사람의 심장은 2개의 심방과 2개의 심실 판막으로 구성되어 있다 심방은 혈액이 들어오는 곳으로 정맥과 연결되어 있으며 심실은 혈액이 나가는 곳으로 동맥과 연결되어 있고 판막은 혈액이 거꾸로 흐르는 것을 막는다 심장의 위쪽에는 우심방과 좌심방이 아래쪽에는 우심실과 좌심실이 위치하고 있다"
    let pieces = run(grow(lecture) + [.end])
    show("Lecture in written style", pieces)
    check(letters(pieces.joined()) == letters(lecture), "every word once")
    check(pieces.contains { $0.hasSuffix("막는다") } && pieces.contains { $0.hasSuffix("위치하고 있다") }, "cut at the end of a sentence")
    check(pieces.allSatisfy { $0.count <= 60 }, "no piece longer than 60 characters")
}

print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

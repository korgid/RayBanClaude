import AVFoundation
import Foundation
import Speech

// Checks for the meeting listening, run by the build before the app is compiled:
//   swiftc RayBanClaude/Services/MeetingSegmenter.swift RayBanClaude/Services/RecognitionSink.swift \
//          RayBanClaude/Services/MeetingCommands.swift Checks/main.swift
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
}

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

print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

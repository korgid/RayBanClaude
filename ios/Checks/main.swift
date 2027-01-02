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

    // Distorted or faint sound shows in the numbers
    let meter = RecognitionSink()
    (0..<20).forEach { _ in meter.append(buffer(seconds: 0.1, level: 1.0)) }
    check((meter.soundStats?.clipped ?? 0) > 0.99 && (meter.soundStats?.format ?? "").contains("48000"), "sound at the limit is reported as distorted, with its format")
    meter.resetSoundStats()
    (0..<20).forEach { _ in meter.append(buffer(seconds: 0.1, level: 0.2)) }
    check((meter.soundStats?.clipped ?? 1) == 0 && abs((meter.soundStats?.loudness ?? 0) - 0.2) < 0.01, "normal sound: nothing at the limit, loudness 20 %")
    meter.resetSoundStats()
    check(meter.soundStats == nil, "no numbers without sound")

    // The forms in which the recognition gets the sound
    func loudness(_ buffer: AVAudioPCMBuffer) -> Float {
        let samples = UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))
        return (samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, samples.count))).squareRoot()
    }
    let piece = buffer(seconds: 0.1, level: 0.02)
    check(SoundShaper(.direct).shape(piece) === piece, "as delivered: the piece itself")
    let copied = SoundShaper(.copy).shape(piece)
    check(copied !== piece && copied.frameLength == piece.frameLength && copied.format == piece.format, "copy: another piece, same sound")
    let voice = SoundShaper(.voice)
    let converted = (0..<10).map { _ in voice.shape(piece) }
    let frames = converted.reduce(0) { $0 + Int($1.frameLength) }
    check(converted.allSatisfy { $0.format.sampleRate == SoundShaper.voiceRate && $0.format.channelCount == 1 }, "16 kHz: every piece is 16 kHz mono")
    check(abs(frames - 16_000) < 800, "16 kHz: 1 s stays 1 s (\(frames) frames)")
    check(abs(loudness(converted[5]) - 0.02) < 0.005, "16 kHz: the loudness stays (\(loudness(converted[5])))")
    let levelled = SoundShaper(.voiceLevelled)
    let raised = (0..<10).map { _ in levelled.shape(piece) }
    check(abs(loudness(raised[5]) - SoundShaper.targetLoudness) < 0.03, "levelled: quiet sound is raised to a voice's level (\(loudness(raised[5])))")
    let loudPiece = buffer(seconds: 0.1, level: 0.5)
    let kept = SoundShaper(.voiceLevelled).shape(loudPiece)
    check(abs(loudness(kept) - 0.5) < 0.05, "levelled: loud sound is left alone (\(loudness(kept)))")
    let faint = SoundShaper(.voiceLevelled).shape(buffer(seconds: 0.1, level: 0.0005))
    check(loudness(faint) <= 0.0005 * SoundShaper.maxGain + 0.001, "levelled: silence is not blown up without limit (\(loudness(faint)))")

    // A recognition gets the kept recording and the live sound in its form
    let formed = RecognitionSink()
    formed.setHolding(true)
    (0..<10).forEach { _ in formed.append(piece) }
    check(formed.heldRecording.count == 10, "the kept recording can be looked at for a test")
    formed.set(SFSpeechAudioBufferRecognitionRequest(), replayHeld: true, sound: .voice)
    (0..<10).forEach { _ in formed.append(piece) }
    check(abs(formed.counters.replayed - 1) < 0.15 && formed.heldRecording.isEmpty, "handing it over in another form loses nothing")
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
    check(recovery.check(loudSeconds: 16, secondsSinceResult: 16) == .nextSound, "still deaf: the next way of preparing the sound")
    check(!recovery.isDeaf, "the user is not told yet")
    check(recovery.check(loudSeconds: 20, secondsSinceResult: 26) == .nextSound && recovery.isDeaf, "no report at all for 26 s, with talk: deaf again, the user is told")
    (0..<6).forEach { _ in _ = recovery.check(loudSeconds: 60, secondsSinceResult: 20) }
    check(recovery.check(loudSeconds: 59, secondsSinceResult: 20) == .wait && recovery.check(loudSeconds: 60, secondsSinceResult: 20) == .nextSound,
          "once every way had its turn: another try once a minute at most")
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

// 12c. The ways of handing the microphone's sound to the recognition are tried in turn, all of them
do {
    print("Ways of handing over the sound")
    var seen: [MeetingSound] = []
    var sound = MeetingSound.voice
    (0..<MeetingSound.allCases.count).forEach { _ in
        seen.append(sound)
        sound = sound.next
    }
    check(Set(seen).count == MeetingSound.allCases.count && sound == .voice, "every way once, then from the start: \(seen.map { $0.english })")
    check(MeetingSound(rawValue: 0) == .voice && MeetingSound(rawValue: 99) == nil, "nothing stored means 16 kHz first; an unknown value is refused")
    check(MeetingSound.allCases.allSatisfy { !$0.english.isEmpty && !$0.korean.isEmpty }, "each has a name for the record")
    // The test of 24 Dec again: in 80 s every way has had its turn
    var replay = MeetingRecovery()
    var loud = 0.0
    var tried: Set<MeetingSound> = [.voice]
    var current = MeetingSound.voice
    stride(from: 5, through: 80, by: 5).forEach { _ in
        loud += 5
        let step = replay.check(loudSeconds: loud, secondsSinceResult: loud)
        if step == .nextSound {
            current = current.next
            tried.insert(current)
        }
        if step != .wait { loud = 0 }
    }
    check(tried.count == MeetingSound.allCases.count, "within 80 s of talk without words all \(MeetingSound.allCases.count) ways were tried (\(tried.count))")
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

print("15. After the wake word only the first sentence is the command")
do {
    let long = MeetingCommands.firstSentence("회의듣기 종료. 그리고 다음 안건은 예산입니다.")
    check(long.command == "회의듣기 종료" && long.rest == "그리고 다음 안건은 예산입니다", "the command ends at the full stop, the rest is talk (\(long))")
    check(MeetingCommands.asksToStop(long.command), "and the command is understood")
    let plain = MeetingCommands.firstSentence("회의듣기 종료")
    check(plain.command == "회의듣기 종료" && plain.rest.isEmpty, "a command without a full stop stays whole")
    let question = MeetingCommands.firstSentence("이 용어가 뭐야? 다음으로 넘어가겠습니다.")
    check(question.command == "이 용어가 뭐야" && question.rest == "다음으로 넘어가겠습니다", "a question ends at its question mark")
    check(MeetingCommands.firstSentence("").command.isEmpty, "the wake word alone gives an empty command")
    check(MeetingCommands.asksToStop("회의듣기 종료.") && !MeetingCommands.asksToStop("오늘 회의는 여기서 종료하고 다음 주 화요일에 다시 모이겠습니다."), "a piece that is only the stop words ends the meeting, a long sentence does not")
}

do {
    print("What this app offers (the user's choice of 2026-12-26)")
    for tool in ["phone_action", "home_work", "take_photo", "audio_output", "meeting", "open_claude", "web_search", "calendar", "nearby", "weather"] {
        check(AppFeatures.offers(tool: tool), "stays: \(tool)")
    }
    for tool in ["notebook", "remember", "forget", "usage_report", "set_mode", ""] {
        check(!AppFeatures.offers(tool: tool), "gone: \(tool)")
    }
    for action in ["read", "add", "save", "discard"] { check(AppFeatures.offers(calendarAction: action), "calendar \(action)") }
    for action in ["delete", ""] { check(!AppFeatures.offers(calendarAction: action), "gone: calendar \(action)") }
    check(AppFeatures.offers(action: "navigate") && AppFeatures.offers(action: "youtube"), "routes and YouTube stay")
    for action in ["timer", "alarm", "cancel_timer", "call", "message", "reminder", "save_photo", "location", ""] {
        check(!AppFeatures.offers(action: action), "gone: phone_action \(action)")
    }
}

print("16. A sentence that is still being said waits for its end before it is judged")
do {
    let cut = MeetingCommands.completeSentences("사람의 심장은 두 개의 심방과 두 개의 심실 판막으로 구성되어 있다. 심방은 혈액이 들어오는 곳으로 정맥과 연결되어 있으며 심실은,")
    check(cut.ready.hasSuffix("구성되어 있다.") && cut.unfinished.hasPrefix("심방은") && cut.unfinished.hasSuffix("심실은,"), "the finished sentence goes, the open one waits")
    let joined = MeetingCommands.completeSentences(cut.unfinished + " 혈액이 나가는 곳으로 동맥과 연결되어 있다.")
    check(joined.ready.hasPrefix("심방은") && joined.ready.hasSuffix("연결되어 있다.") && joined.unfinished.isEmpty, "with the next piece it is whole and goes")
    check(MeetingCommands.completeSentences("그래서 제 생각에는").ready.isEmpty, "a short piece without an end waits")
    let endless = String(repeating: "그리고 또 ", count: 30)
    check(MeetingCommands.completeSentences(endless).ready == endless, "talk that never ends a sentence is judged after \(MeetingCommands.maxUnfinishedLetters) letters")
    let longTail = "네. " + endless
    check(MeetingCommands.completeSentences(longTail).unfinished.isEmpty, "and a long open rest goes along")
    check(MeetingCommands.completeSentences("").ready.isEmpty && MeetingCommands.completeSentences("").unfinished.isEmpty, "nothing stays nothing")
}

print("17. Half an explanation is not read out, and only spaces change in the saved record")
do {
    check(!MeetingCommands.isWholeSentence("그림을 그린 천이나 종이 한 장을"), "an explanation cut in the middle is known")
    check(MeetingCommands.isWholeSentence("가까운 친척끼리 하는 결혼이에요.") && MeetingCommands.isWholeSentence("맞습니다. 구호예요(라틴어)"), "a whole one passes")
    check(!MeetingCommands.isWholeSentence("  "), "nothing is not a sentence")
    let originals = ["모두 외삼촌 황제 에게 보내 는 성장 보고서 였 죠.", "첫 왕 비가 떠 나자 그 는 재혼 했 죠.", "동생 마르가리타 는 화 무가 됐 죠."]
    let answer = "1|모두 외삼촌 황제에게 보내는 성장 보고서였죠.\n2|첫 왕비가 떠나자 그는 재혼했죠.\n3|동생 마르가리타는 왕비가 됐죠.\n4|없던 줄"
    let fixed = MeetingCommands.respacedLines(answer: answer, originals: originals)
    check(fixed[0] == "모두 외삼촌 황제에게 보내는 성장 보고서였죠." && fixed[1] == "첫 왕비가 떠나자 그는 재혼했죠.", "lines with only their spaces changed are taken")
    check(fixed[2] == originals[2], "a line whose letters were changed (화무 → 왕비) keeps its original")
    check(fixed.count == 3, "a line too many is ignored")
    check(MeetingCommands.respacedLines(answer: "죄송하지만 할 수 없어요", originals: originals) == originals, "an answer in another form changes nothing")
    check(MeetingCommands.respacedLines(answer: "2|첫 왕비가 떠나자 그는 재혼했죠.", originals: originals)[0] == originals[0], "a missing line keeps its original")
}

print("18. Another language is known, its interpretation is read as answered, and the pieces get shorter")
do {
    check(MeetingCommands.isForeign("The tribal chieftain called for the boy."), "English is another language")
    check(MeetingCommands.isForeign("うちの中学は弁当制で") && MeetingCommands.isForeign("开饭时间早上9点至下午5点。"), "so are Japanese and Chinese")
    check(!MeetingCommands.isForeign("조금만 생각을 하면서 살면 훨씬 편할 거야."), "Korean is not")
    check(!MeetingCommands.isForeign("MSDS는 지난달 TWA 기준으로 다시 작성했습니다."), "Korean with foreign terms stays Korean")
    check(MeetingCommands.isForeign("네 the audit documents are due by March 3rd, not April"), "mostly English with a Korean word is interpreted")
    check(!MeetingCommands.isForeign("OK") && !MeetingCommands.isForeign("1392700 2.6"), "a scrap or bare numbers are not a language")
    let plain = MeetingCommands.interpretation("KO|감사 자료는 3월 3일까지 내야 해요.")
    check(plain.whole == "감사 자료는 3월 3일까지 내야 해요." && plain.say == plain.whole, "one line is said as it is")
    let behind = MeetingCommands.interpretation("KO|감사 자료는 4월이 아니라 3월 3일까지 내야 한다고 해요.\nSAY|감사 자료, 4월 아닌 3월 3일까지.")
    check(behind.whole.contains("내야 한다고") && behind.say == "감사 자료, 4월 아닌 3월 3일까지.", "behind: the short one is said, the whole one kept")
    check(MeetingCommands.interpretation("SKIP").whole.isEmpty && MeetingCommands.interpretation("ko|SKIP").whole.isEmpty, "noise gives nothing")
    check(MeetingCommands.interpretation("감사 자료는 내일까지예요.").whole == "감사 자료는 내일까지예요.", "an answer without the mark is still used")
    check(MeetingCommands.quickPace(was: false, koreanInARow: 0, foreign: true), "the first foreign piece shortens the pieces")
    check(MeetingCommands.quickPace(was: true, koreanInARow: 2, foreign: false), "two Korean pieces in between change nothing")
    check(!MeetingCommands.quickPace(was: true, koreanInARow: 3, foreign: false), "three Korean pieces in a row: normal pieces again")
    check(!MeetingCommands.quickPace(was: false, koreanInARow: 9, foreign: false), "Korean stays at normal pieces")
}

print("19. The meeting starts on a clear short command")
do {
    check(["회의듣기 시작", "회의 듣기 시작해 줘", "회의듣기", "회의 들어 줘", "start the meeting", "미팅 시작"].allSatisfy(MeetingCommands.asksToStart), "the usual words start it")
    check(!MeetingCommands.asksToStart("듣기시작") && !MeetingCommands.asksToStart("기능듣기") && !MeetingCommands.asksToStart("안경으로 듣기"), "the other listening commands do not")
    check(!MeetingCommands.asksToStart("회의듣기 종료") && !MeetingCommands.asksToStart("회의 기록 읽어 줘"), "ending or reading a record does not")
    check(!MeetingCommands.asksToStart("내일 회의 시작 시간이 몇 시인지 일정에서 찾아서 알려 줘"), "a long sentence is a question, not the command")
}

print("20. Live translation starts and ends on its own words")
do {
    check(["실시간 번역 시작", "실시간 번역", "통역 시작해 줘", "실시간 통역 켜 줘", "start live translation"].allSatisfy(MeetingCommands.asksToInterpret), "the usual words start it")
    check(!MeetingCommands.asksToInterpret("이거 번역해 줘") && !MeetingCommands.asksToInterpret("이 문장 영어로 번역해서 알려 줘"), "a request to translate something is a question")
    check(!MeetingCommands.asksToInterpret("회의듣기 시작") && !MeetingCommands.asksToStart("실시간 번역 시작"), "the two starts do not take each other's words")
    check(!MeetingCommands.asksToInterpret("실시간 번역 종료"), "ending is not starting")
    check(MeetingCommands.asksToStop("회의 듣지 마"), "not to listen any more ends it, too")
    check(MeetingCommands.asksToStop("실시간 번역 종료", interpreting: true) && MeetingCommands.asksToStop("통역 끝", interpreting: true), "it ends on its own name")
    check(!MeetingCommands.asksToStop("번역 끝났어요") && MeetingCommands.asksToStop("회의듣기 종료", interpreting: true), "in a meeting these words are talk; the meeting words still end both")
}

print("21. An unfinished sentence waits for its end, and the app's own interpretation is not heard as talk")
do {
    let fresh = "I gave out homework assignments when the work came back. I calculated grades what struck me?"
    let kept = MeetingCommands.interpretation("KO|숙제를 내 주고, 걷은 뒤에는 성적을 계산했어요.\nREST|what struck me?", of: fresh)
    check(kept.rest == "what struck me?" && kept.whole.hasPrefix("숙제를"), "the beginning of the next sentence is kept back")
    check(MeetingCommands.interpretation("REST|When I was 27 years old.", of: "When I was 27 years old.").rest.isEmpty, "all of it can never be kept back")
    check(MeetingCommands.interpretation("KO|네.\nREST|something never said", of: fresh).rest.isEmpty, "words that are not the end of the piece are not kept back")
    let only = MeetingCommands.interpretation("REST|what struck me?", of: fresh)
    check(only.whole.isEmpty && only.rest == "what struck me?", "a line of kept words is never read out as Korean")
    check(MeetingCommands.interpretation("KO|네.", of: fresh).rest.isEmpty, "without the line nothing waits")
    // From the iPhone's record of 2026-12-26: the end of one interpretation and the next one in a single piece
    let said = ["그래서 질문했습니다. 학년이 끝날 때까지 어떤 교사들이 여전히 교직에 남아 있을까요?", "그리고 그중에서 누가 가장 효과적일까요?"]
    check(MeetingCommands.isEcho("날까지 어떤 교석들이 여자들이 교직 에 남아있 을까요그 중 누가 가장 효과적 일까요?", of: said), "two interpretations heard back in one piece are known as the app's own voice")
    check(!MeetingCommands.isEcho("다음 분기 감사 일정은 3월 둘째 주로 잡았습니다", of: said), "other Korean talk is still talk")
}

print("22. The live translation knows which language it is started for")
do {
    check(InterpretLanguage.named(in: "일본어 번역 시작") == .japanese && InterpretLanguage.named(in: "영어") == .english, "the language is heard in the command or as the answer")
    check(InterpretLanguage.named(in: "광둥어 통역") == .cantonese && InterpretLanguage.named(in: "중국어로 해 줘") == .chinese, "Cantonese is not taken for Chinese")
    check(InterpretLanguage.named(in: "실시간 번역 시작") == nil, "no language named: the app asks")
    check(MeetingCommands.asksToInterpret("일본어 번역") && MeetingCommands.asksToInterpret("영어 통역 시작"), "language and word start it")
    check(!MeetingCommands.asksToInterpret("이거 일본어로 번역해 줘") && !MeetingCommands.asksToInterpret("일본어"), "a request to translate something, or the bare language, does not")
    for text in ["영어", "일본어요", "일본어로 해 줘", "중국어 번역해 주세요", "음 광둥어", "English please"] { check(InterpretLanguage.answer(in: text) != nil, "an answer to the question for the language: \(text)") }
    for text in ["영어로 메일 써 줘", "일본어 공부하는 법 알려 줘", "중국어 회의는 언제야", "아니"] { check(InterpretLanguage.answer(in: text) == nil, "no answer, something new: \(text)") }
    check(InterpretLanguage.japanese.code == "ja" && InterpretLanguage.cantonese.code == "yue", "the engine gets its own name for the language")
}

print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

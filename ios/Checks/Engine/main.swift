import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif

// Checks for the meeting's own recognition, run by the build before the app is compiled:
//   swiftc -import-objc-header Engine/Bridging-Header.h -I <engine>/include -L <engine>/lib -lsherpa-onnx-c-api \
//          RayBanClaude/Services/MeetingChunker.swift RayBanClaude/Services/MeetingTranscriber.swift \
//          RayBanClaude/Services/MeetingListener.swift RayBanClaude/Services/RecognitionSink.swift \
//          RayBanClaude/Services/MeetingRecovery.swift Checks/Engine/main.swift
//   engine-checks <model.onnx> <tokens.txt> <korean.wav> [<another recording.wav> …]
// Without arguments only the cutting is checked. With them the real model writes down real Korean speech,
// cut into pieces exactly as in the app – also quiet, and with noise under it.

var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}

/// The same numbers on every run
struct Dice {
    var state: UInt64 = 0x2545_F491_4F6C_DD1D
    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state % 20_001) / 10_000 - 1
    }
}

var dice = Dice()

func noise(seconds: Double, level: Float) -> [Float] {
    (0..<Int(seconds * Double(MeetingChunker.rate))).map { _ in dice.next() * level }
}

/// The sound arrives in blocks of uneven size, as from a microphone
func feed(_ sound: [Float], into chunker: inout MeetingChunker) -> [[Float]] {
    var pieces: [[Float]] = []
    var position = 0
    var block = 700
    while position < sound.count {
        let end = min(sound.count, position + block)
        pieces += chunker.add(Array(sound[position..<end]))
        position = end
        block = block == 700 ? 4_096 : (block == 4_096 ? 1_333 : 700)
    }
    return pieces
}

func seconds(_ piece: [Float]) -> Double { Double(piece.count) / Double(MeetingChunker.rate) }

print("1. Talk with pauses is cut in the pauses")
do {
    // 5 s talk, 0.8 s pause, 6 s talk, 0.8 s pause, 3 s talk
    let sound = noise(seconds: 5, level: 0.2) + noise(seconds: 0.8, level: 0.002) + noise(seconds: 6, level: 0.2)
        + noise(seconds: 0.8, level: 0.002) + noise(seconds: 3, level: 0.2)
    var chunker = MeetingChunker()
    var pieces = feed(sound, into: &chunker)
    check(pieces.count == 2, "two pieces are complete (\(pieces.count))")
    check(pieces.first.map { abs(seconds($0) - 5.2) < 0.25 } ?? false, "the first ends in the first pause (\(pieces.first.map(seconds) ?? 0) s)")
    check(pieces.dropFirst().first.map { abs(seconds($0) - 6.8) < 0.25 } ?? false, "the second ends in the second pause (\(pieces.dropFirst().first.map(seconds) ?? 0) s)")
    if let rest = chunker.flush() { pieces.append(rest) }
    check(pieces.count == 3, "the rest comes at the end")
    check(pieces.reduce(0) { $0 + $1.count } == sound.count, "no sample is lost or doubled")
    check(pieces.flatMap { $0 } == sound, "the pieces in a row are the sound itself")
}

print("2. Talk without any pause is cut after 12 s at the latest, at its quietest moment")
do {
    let sound = noise(seconds: 9, level: 0.2) + noise(seconds: 0.2, level: 0.05) + noise(seconds: 30, level: 0.2)
    var chunker = MeetingChunker()
    var pieces = feed(sound, into: &chunker)
    check(pieces.allSatisfy { seconds($0) <= MeetingChunker.maxSeconds + 0.01 }, "no piece is longer than 12 s (\(pieces.map { String(format: "%.1f", seconds($0)) }))")
    check(pieces.allSatisfy { seconds($0) >= MeetingChunker.maxSeconds / 2 }, "and none shorter than 6 s")
    check(pieces.first.map { abs(seconds($0) - 9.1) < 0.2 } ?? false, "the first cut is in the quieter moment at 9 s (\(pieces.first.map(seconds) ?? 0) s)")
    if let rest = chunker.flush() { pieces.append(rest) }
    check(pieces.flatMap { $0 } == sound, "nothing is lost")
}

print("2b. While another language is interpreted the pieces are shorter, and nothing is lost when the pace changes")
do {
    let sound = noise(seconds: 3.5, level: 0.2) + noise(seconds: 0.8, level: 0.002) + noise(seconds: 30, level: 0.2)
    var chunker = MeetingChunker()
    chunker.quick = true
    var pieces = feed(Array(sound.prefix(20 * MeetingChunker.rate)), into: &chunker)
    check(pieces.first.map { abs(seconds($0) - 3.7) < 0.25 } ?? false, "a pause after 3.5 s already ends a piece (\(pieces.first.map(seconds) ?? 0) s)")
    check(pieces.allSatisfy { seconds($0) <= MeetingChunker.quickMaxSeconds + 0.01 }, "no piece is longer than 8 s (\(pieces.map { String(format: "%.1f", seconds($0)) }))")
    chunker.quick = false
    pieces += feed(Array(sound.dropFirst(20 * MeetingChunker.rate)), into: &chunker)
    if let rest = chunker.flush() { pieces.append(rest) }
    check(pieces.flatMap { $0 } == sound, "the pieces in a row are still the sound itself")
}

print("3. Silence, a pause right at the start, a tiny rest")
do {
    var chunker = MeetingChunker()
    let silent = feed([Float](repeating: 0, count: 30 * MeetingChunker.rate), into: &chunker)
    check(silent.count >= 2 && silent.allSatisfy { MeetingChunker.isSilence($0) && seconds($0) <= MeetingChunker.maxSeconds }, "silence comes in pieces of at most 12 s and is known as silence")
    chunker.reset()
    check(chunker.pendingSeconds == 0, "reset empties the piece")
    let early = feed(noise(seconds: 1, level: 0.2) + noise(seconds: 2, level: 0.001) + noise(seconds: 2, level: 0.2), into: &chunker)
    check(early.isEmpty, "a pause before 4 s does not cut")
    chunker.reset()
    _ = chunker.add(noise(seconds: 0.3, level: 0.2))
    check(chunker.flush() == nil, "a rest under half a second is dropped")
    check(!MeetingChunker.isSilence(noise(seconds: 1, level: 0.05)), "quiet talk is not silence")
}

print("4. What counts as talk, and what is handed on")
do {
    check(!MeetingChunker.isTalk("그."), "one syllable is no talk")
    check(!MeetingChunker.isTalk(""), "nothing is no talk")
    check(MeetingChunker.isTalk("네, 맞습니다."), "a short answer is talk")
    check(MeetingChunker.clean("<|ko|><|NEUTRAL|><|Speech|><|withitn|>회의를  시작합니다.") == "회의를 시작합니다.", "the recognition's marks are removed")
    var counts = MeetingEngineCounts()
    counts.note(seconds: 12, loudness: 0.05, work: 1, text: "그.")
    counts.note(seconds: 12, loudness: 0.05, work: 1, text: "")
    counts.note(seconds: 12, loudness: 0.05, work: 1, text: "")
    check(!counts.isDeaf, "36 s of talk without a word: not deaf yet")
    counts.note(seconds: 12, loudness: 0.05, work: 2, text: "")
    check(counts.isDeaf, "48 s: deaf")
    counts.note(seconds: 5, loudness: 0.05, work: 0.5, text: "회의를 시작합니다.")
    check(!counts.isDeaf && counts.withText == 1 && counts.letters == 8 && counts.slowestPiece == 2, "a sentence ends it, and the numbers are right")
    var quiet = MeetingEngineCounts()
    (0..<10).forEach { _ in quiet.note(seconds: 12, loudness: 0.004, work: 1, text: "") }
    check(!quiet.isDeaf, "a quiet room without words is not deaf")
}

/// 16-bit, one channel, 16 kHz – the form of the model's own samples
func readWave(_ path: String) -> [Float]? {
    guard let data = FileManager.default.contents(atPath: path), data.count > 44 else { return nil }
    let bytes = [UInt8](data)
    // Find the "data" part
    var position = 12
    while position + 8 <= bytes.count {
        let name = String(bytes: bytes[position..<position + 4], encoding: .ascii) ?? ""
        let size = Int(bytes[position + 4]) | Int(bytes[position + 5]) << 8 | Int(bytes[position + 6]) << 16 | Int(bytes[position + 7]) << 24
        if name == "data" {
            let start = position + 8
            let end = min(bytes.count, start + size)
            return stride(from: start, to: end - 1, by: 2).map { Float(Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8)) / 32_768 }
        }
        position += 8 + size + (size % 2)
    }
    return nil
}

func letters(_ text: String) -> String { String(text.filter { $0.isLetter || $0.isNumber }) }

/// The way of the app: cut, leave out silence, write down, keep talk
func writeDown(_ sound: [Float], with transcriber: MeetingTranscriber) -> (texts: [String], counts: MeetingEngineCounts) {
    var chunker = MeetingChunker()
    var pieces = feed(sound, into: &chunker)
    if let rest = chunker.flush() { pieces.append(rest) }
    var counts = MeetingEngineCounts()
    var texts: [String] = []
    pieces.forEach { piece in
        guard !MeetingChunker.isSilence(piece) else { return }
        let start = Date()
        let text = transcriber.transcribe(piece)
        counts.note(seconds: seconds(piece), loudness: MeetingChunker.loudness(piece), work: Date().timeIntervalSince(start), text: text)
        if MeetingChunker.isTalk(text) { texts.append(text) }
    }
    return (texts, counts)
}

let arguments = CommandLine.arguments
if arguments.count >= 4 {
    print("5. The real model writes down real Korean speech")
    let made = MeetingTranscriber(model: arguments[1], tokens: arguments[2], language: "ko", threads: 2)
    check(made != nil, "the model loads")
    check(MeetingTranscriber(model: arguments[1] + ".missing", tokens: arguments[2], language: "ko", threads: 2) == nil, "a missing model is no recognizer (and no crash)")
    if let transcriber = made, let speech = readWave(arguments[3]) {
        let whole = transcriber.transcribe(speech)
        print("        heard: \(whole)")
        let reference = letters(whole)
        check(reference.count >= 8, "the sample is written down (\(reference.count) letters)")
        check(whole.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }, "in Korean letters")
        check(!whole.contains("<"), "without the recognition's marks")

        // A meeting: the sentence four times with pauses, then silence, quiet as in the user's room (5 %)
        let level = MeetingChunker.loudness(speech)
        let quiet = speech.map { $0 * (0.05 / max(level, 0.0001)) }
        let gap = noise(seconds: 1.2, level: 0.0005)
        let meeting = (0..<4).flatMap { _ in quiet + gap } + [Float](repeating: 0, count: 14 * MeetingChunker.rate)
        let result = writeDown(meeting, with: transcriber)
        let heard = letters(result.texts.joined())
        print("        pieces \(result.counts.pieces), with text \(result.counts.withText), work \(String(format: "%.1f", result.counts.workSeconds)) s for \(Int(result.counts.heardSeconds)) s")
        check(Double(heard.count) >= Double(reference.count) * 4 * 0.85 && Double(heard.count) <= Double(reference.count) * 4 * 1.15,
              "four times the sentence at 5 % level, cut into pieces: about four times the letters (\(heard.count) of \(reference.count * 4))")
        check(!result.counts.isDeaf, "that is not 'deaf'")
        check(result.counts.workSeconds < result.counts.heardSeconds / 2, "writing is at least twice as fast as the talk")

        // Noise under the talk (16 dB below it)
        let noisy = zip(meeting, noise(seconds: Double(meeting.count) / Double(MeetingChunker.rate), level: 0.014)).map { $0 + $1 }
        let underNoise = letters(writeDown(noisy, with: transcriber).texts.joined())
        check(Double(underNoise.count) >= Double(reference.count) * 4 * 0.7, "with noise under it most of it is still there (\(underNoise.count) of \(reference.count * 4))")

        // Only noise: nothing may be handed on as talk
        let onlyNoise = writeDown(noise(seconds: 30, level: 0.02), with: transcriber)
        print("        only noise: \(onlyNoise.texts)")
        check(letters(onlyNoise.texts.joined()).count <= 6, "noise alone gives (almost) no words")

        arguments.dropFirst(4).forEach { path in
            guard let recording = readWave(path) else { return check(false, "\(path) can be read") }
            let result = writeDown(recording, with: transcriber)
            print("        \(path): \(Int(result.counts.heardSeconds)) s, pieces \(result.counts.pieces), with text \(result.counts.withText), work \(String(format: "%.1f", result.counts.workSeconds)) s")
            result.texts.forEach { print("          \($0)") }
            check(result.counts.letters >= Int(result.counts.heardSeconds * 2), "\(path): more than two letters per second (\(result.counts.letters))")
        }
    } else {
        check(false, "the sample \(arguments[3]) can be read")
    }
} else {
    print("5. (no model given – the cutting alone was checked)")
}

#if canImport(AVFoundation)
/// The sound as the iPhone's microphone delivers it: 48 kHz, in buffers of 4096 frames
func microphoneBuffers(_ sound: [Float]) -> [AVAudioPCMBuffer] {
    guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false) else { return [] }
    // Three samples for one, with straight lines between them
    let fine: [Float] = sound.indices.flatMap { index -> [Float] in
        let next = index + 1 < sound.count ? sound[index + 1] : sound[index]
        return [sound[index], sound[index] + (next - sound[index]) / 3, sound[index] + (next - sound[index]) * 2 / 3]
    }
    return stride(from: 0, to: fine.count, by: 4_096).compactMap { start in
        let count = min(4_096, fine.count - start)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        (0..<count).forEach { data[0][$0] = fine[start + $0] }
        return buffer
    }
}

/// Lets the main thread work until the listener has nothing left to write
func settle(_ listener: MeetingListener, pieces: Int, seconds: Double = 60) {
    let deadline = Date().addingTimeInterval(seconds)
    while listener.counts.pieces < pieces, Date() < deadline {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
}

if arguments.count >= 4, let speech = readWave(arguments[3]) {
    print("6. The way through the app: microphone buffers at 48 kHz in, written pieces out on the main thread")
    let level = MeetingChunker.loudness(speech)
    let quiet = speech.map { $0 * (0.05 / max(level, 0.0001)) }
    let reference = letters(MeetingTranscriber(model: arguments[1], tokens: arguments[2], language: "ko", threads: 2)?.transcribe(speech) ?? "")
    let meeting = (0..<4).flatMap { _ in quiet + noise(seconds: 1.2, level: 0.0005) }
    let buffers = microphoneBuffers(meeting)
    check(!buffers.isEmpty, "the sound is there as microphone buffers (\(buffers.count))")

    let listener = MeetingListener()
    var loads = 0
    listener.makeTranscriber = {
        loads += 1
        return MeetingTranscriber(model: arguments[1], tokens: arguments[2], language: "ko", threads: 2)
    }
    var texts: [String] = []
    var onMain = true
    listener.onText = { text in
        onMain = onMain && Thread.isMainThread
        texts.append(text)
    }
    var failed = 0
    listener.onFailure = { failed += 1 }

    buffers.prefix(20).forEach(listener.append)
    check(listener.counts.pieces == 0 && texts.isEmpty, "nothing is taken before the listening starts")
    listener.begin()
    listener.start()
    // From another thread, as the recording does it
    let done = DispatchSemaphore(value: 0)
    DispatchQueue.global().async {
        buffers.forEach(listener.append)
        done.signal()
    }
    done.wait()
    listener.pause()
    settle(listener, pieces: 4)
    let heard = letters(texts.joined())
    print("        \(texts)")
    check(Double(heard.count) >= Double(reference.count) * 4 * 0.85 && Double(heard.count) <= Double(reference.count) * 4 * 1.15,
          "the four sentences arrive (\(heard.count) of \(reference.count * 4) letters)")
    check(onMain, "on the main thread")
    check(listener.unusablePieces == 0, "every buffer could be brought to 16 kHz")
    check(loads == 1 && failed == 0, "the model is opened once")
    check(listener.counts.skipped == 0, "nothing was left out for being behind")

    // After the pause the listening goes on with the same meeting
    listener.start()
    microphoneBuffers(quiet).forEach(listener.append)
    listener.pause()
    settle(listener, pieces: listener.counts.pieces + 1, seconds: 20)
    check(letters(texts.joined()).count > heard.count, "after a pause it goes on writing")

    // A meeting that ended hands nothing to the next one
    listener.start()
    microphoneBuffers(quiet).forEach(listener.append)
    let before = texts.count
    listener.end()
    listener.begin()
    RunLoop.main.run(until: Date().addingTimeInterval(3))
    check(texts.count == before && listener.counts.pieces == 0, "what an ended meeting still had in the works stays out of the next one")
    listener.end()

    // Bringing 48 kHz to 16 kHz buffer by buffer must not tear the sound at the buffers' edges: a pure tone stays pure
    do {
        let tone: [Float] = (0..<(48_000 * 4)).map { Float(sin(2 * Double.pi * 1_000 * Double($0) / 48_000)) * 0.3 }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: 1, interleaved: false) else { fatalError() }
        let shaper = SoundShaper(.voice)
        var voice: [Float] = []
        stride(from: 0, to: tone.count, by: 4_096).forEach { start in
            let count = min(4_096, tone.count - start)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let data = buffer.floatChannelData else { return }
            buffer.frameLength = AVAudioFrameCount(count)
            (0..<count).forEach { data[0][$0] = tone[start + $0] }
            let shaped = shaper.shape(buffer)
            if let out = shaped.floatChannelData, shaped.format.sampleRate == 16_000 {
                voice += Array(UnsafeBufferPointer(start: out[0], count: Int(shaped.frameLength)))
            }
        }
        // Without the first tenth of a second (the filter settles), fit a 1 kHz tone and look at what is left over
        let body = Array(voice.dropFirst(1_600))
        let sines = body.indices.map { Float(sin(2 * Double.pi * 1_000 * Double($0) / 16_000)) }
        let cosines = body.indices.map { Float(cos(2 * Double.pi * 1_000 * Double($0) / 16_000)) }
        let a = 2 * zip(body, sines).reduce(Float(0)) { $0 + $1.0 * $1.1 } / Float(body.count)
        let b = 2 * zip(body, cosines).reduce(Float(0)) { $0 + $1.0 * $1.1 } / Float(body.count)
        let total = body.reduce(Float(0)) { $0 + $1 * $1 }
        let left = body.indices.reduce(Float(0)) { sum, index in
            let rest = body[index] - a * sines[index] - b * cosines[index]
            return sum + rest * rest
        }
        let purity = 10 * log10(Double(total) / Double(max(left, 1e-12)))
        print("        1 kHz tone through the conversion: \(voice.count) samples of \(tone.count / 3), purity \(String(format: "%.1f", purity)) dB")
        check(abs(voice.count - tone.count / 3) < 400, "the conversion keeps the length (\(voice.count) of \(tone.count / 3))")
        check(purity > 25, "and does not tear the sound at the buffers' edges (\(String(format: "%.1f", purity)) dB)")
    }

    // No model: said once, and no crash
    let broken = MeetingListener()
    var breaks = 0
    broken.makeTranscriber = { nil }
    broken.onFailure = { breaks += 1 }
    broken.begin()
    broken.start()
    buffers.forEach(broken.append)
    broken.pause()
    RunLoop.main.run(until: Date().addingTimeInterval(1.5))
    check(breaks == 1, "a model that cannot be opened is reported once (\(breaks))")
}
#endif

print(failures == 0 ? "ALL CHECKS PASSED" : "\(failures) CHECK(S) FAILED")
exit(failures == 0 ? 0 : 1)

import AVFoundation
import Foundation
import Speech

// Probe: does the number of hint words or the dictation hint silence a recognition? Synthetic speech only.
setvbuf(stdout, nil, _IONBF, 0)
let path = CommandLine.arguments[1]
let localeId = CommandLine.arguments[2]
let wake = ["Hey Claude", "Oye Claude", "Claude", "Claudi", "헤이 클로드", "클로드", "클로드야", "AI 클로드", "에이아이 클로드", "댓와일러", "한국댓와일러", "Datwyler"]

print("== locale \(localeId), auth \(SFSpeechRecognizer.authorizationStatus().rawValue)")
if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
    SFSpeechRecognizer.requestAuthorization { print("auth answer \($0.rawValue)") }
    RunLoop.main.run(until: Date().addingTimeInterval(6))
}
print("auth now \(SFSpeechRecognizer.authorizationStatus().rawValue)")
guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeId)) else {
    print("no recognizer for \(localeId)")
    exit(0)
}
print("available \(recognizer.isAvailable), on-device supported \(recognizer.supportsOnDeviceRecognition)")

func run(_ name: String, strings: [String], dictation: Bool, onDevice: Bool) {
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    request.addsPunctuation = true
    request.contextualStrings = strings
    if dictation { request.taskHint = .dictation }
    request.requiresOnDeviceRecognition = onDevice
    var callbacks = 0
    var last = ""
    var failure = "-"
    var done = false
    let task = recognizer.recognitionTask(with: request) { result, error in
        callbacks += 1
        if let result {
            last = result.bestTranscription.formattedString
            if result.isFinal { done = true }
        }
        if let error {
            failure = "\(error)"
            done = true
        }
    }
    guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else {
        print("\(name): cannot read audio")
        return
    }
    let format = file.processingFormat
    while !done {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { break }
        do { try file.read(into: buffer) } catch { break }
        if buffer.frameLength == 0 { break }
        request.append(buffer)
        RunLoop.main.run(until: Date().addingTimeInterval(Double(buffer.frameLength) / format.sampleRate))
    }
    RunLoop.main.run(until: Date().addingTimeInterval(6))
    print("\(name): open – callbacks \(callbacks), text [\(last)], error \(failure)")
    request.endAudio()
    let limit = Date().addingTimeInterval(12)
    while !done, Date() < limit { RunLoop.main.run(until: Date().addingTimeInterval(0.2)) }
    print("\(name): ended – callbacks \(callbacks), final \(done), text [\(last)], error \(failure)")
    task.cancel()
    RunLoop.main.run(until: Date().addingTimeInterval(1))
}

let all = wake + MeetingVocabulary.terms
print("hint words in the app: \(all.count)")
let modes = recognizer.supportsOnDeviceRecognition ? [true, false] : [false]
modes.forEach { onDevice in
    let where_ = onDevice ? "device" : "server"
    run("\(where_) plain 12", strings: wake, dictation: false, onDevice: onDevice)
    run("\(where_) dictation 12", strings: wake, dictation: true, onDevice: onDevice)
    run("\(where_) dictation 100", strings: Array(all.prefix(100)), dictation: true, onDevice: onDevice)
    run("\(where_) dictation \(all.count) (as in the app)", strings: all, dictation: true, onDevice: onDevice)
    run("\(where_) plain \(all.count)", strings: all, dictation: false, onDevice: onDevice)
}

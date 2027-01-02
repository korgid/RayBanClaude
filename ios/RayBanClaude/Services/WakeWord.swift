import Foundation
import AVFoundation

/// Detects the wake word (“Hey Claude” or “Claudi”) in the speech recognition text
/// and returns the rest of the sentence as the command.
///
/// “Claude” alone is deliberately not enough – otherwise every conversation *about* Claude would trigger it.
/// The list contains typical mishearings by the speech recognizer, including German ones (“Hey Cloud”, “Klaudi”).
enum WakeWord {
    struct Match: Equatable {
        /// The actual command starts here in the original text
        let commandStart: String.Index
    }

    /// Word sequences (already normalized: lowercase, no accents)
    static let phrases: [[String]] = [
        ["hey", "claude"], ["hey", "cloud"], ["hey", "claud"], ["hey", "klaud"], ["hey", "clod"], ["hey", "klod"],
        ["hey", "claudi"], ["hey", "klaudi"],
        ["oye", "claude"], ["oye", "claud"], ["oye", "clod"], ["oye", "claudi"], ["ey", "claude"], ["ei", "claude"], ["hola", "claude"],
        ["hi", "claude"], ["hallo", "claude"], ["hello", "claude"], ["ok", "claude"], ["okay", "claude"], ["he", "claude"], ["hei", "claude"],
        ["claudi"], ["klaudi"], ["claudie"], ["klaudie"], ["clodi"], ["glaudi"],
        // Korean recognizer (ko-KR) writes the wake word in Hangul
        ["헤이", "클로드"], ["해이", "클로드"], ["헤이", "클라우드"], ["헤이", "클로즈"], ["헤이", "끌로드"], ["헤이", "클로드야"],
        ["헤이클로드"], ["안녕", "클로드"], ["클로드야"], ["끌로드야"], 
        // “AI Claude” – spoken “에이아이 클로드” (also accepted in the order “아이 에이 클로드”)
        ["에이아이", "클로드"], ["에이", "아이", "클로드"], ["아이", "에이", "클로드"], ["아이에이", "클로드"],
        ["ai", "클로드"], ["ai", "claude"], ["a", "i", "claude"], ["a", "i", "클로드"],
        ["에이아이", "클라우드"], ["ai", "클라우드"], ["ai", "cloud"],
    ]

    /// Helps the speech recognizer spell these words correctly
    static var contextualStrings: [String] { [CallNames.current.own, CallNames.current.own + "야", CallNames.current.claude] + fixedStrings }
    private static let fixedStrings = ["Hey Claude", "Oye Claude", "Claude", "Claudi", "헤이 클로드", "클로드", "클로드야", "AI 클로드", "에이아이 클로드",
                                    "댓와일러", "한국댓와일러", "Datwyler"]

    /// Display text in the app
    static var displayName: String { tr("“AI 클로드”, “헤이 클로드”, “클로드야” or “\(CallNames.current.own)야”", "“AI 클로드”, “헤이 클로드”, “클로드야” 또는 “\(CallNames.current.own)야”") }

    static func normalize(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US")).lowercased()
    }

    /// Earliest wake word in the text, or nil
    static func match(in text: String) -> Match? {
        var words: [(word: String, range: Range<String.Index>)] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .byWords) { substring, range, _, _ in
            if let substring { words.append((normalize(substring), range)) }
        }
        for start in words.indices {
            for phrase in phrases + CallNames.current.wakePhrases where start + phrase.count <= words.count {
                let candidate = words[start..<(start + phrase.count)].map(\.word)
                if candidate == phrase {
                    return Match(commandStart: words[start + phrase.count - 1].range.upperBound)
                }
            }
        }
        return nil
    }

    /// Command after the wake word, without leading punctuation (“Hey Claude, what do you see?” → “what do you see?”)
    static func command(in text: String) -> String? {
        guard let match = match(in: text) else { return nil }
        let trimSet = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        return String(text[match.commandStart...]).trimmingCharacters(in: trimSet)
    }
}

/// Short two-tone chime as “I'm listening” feedback – generated in memory
/// and played over the active audio route (so also through the glasses).
@MainActor
final class Chime {
    static let shared = Chime()
    private var player: AVAudioPlayer?
    private let wav = Chime.makeWAV()
    private let endWav = Chime.makeWAV(tones: [(880, 0.10), (587, 0.14)])
    /// How long the ending tones take, with a little room
    static let endLength: UInt64 = 450_000_000
    /// One soft "띵": what you said has been understood
    private let heardWav = Chime.makeWAV(tones: [(1047, 0.16)])
    private let shutterWav = Chime.makeShutterWAV()
    /// One second of nothing, to be repeated
    static let silence = Chime.makeWAV(tones: [(0, 1)])

    // Working beep: a short "띠" repeated like a ringing tone until the answer starts
    private let beepWav = Chime.makeWAV(tones: [(880, 0.08)])
    private var beepPlayer: AVAudioPlayer?
    private var beepTimer: Timer?
    private var beepCount = 0
    /// Quiet on purpose: it only says "still working" and must not startle (0.5 was too loud on the glasses)
    private static let beepVolume: Float = 0.12
    private let beepInterval: TimeInterval = 1.2
    /// Stops by itself after about 20 seconds – a hanging request must not beep forever
    private let beepMaxCount = 17

    func startWorkingBeep() {
        stopWorkingBeep()
        beepCount = 0
        playBeep()
        beepTimer = Timer.scheduledTimer(withTimeInterval: beepInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.playBeep() }
        }
    }

    func stopWorkingBeep() {
        beepTimer?.invalidate()
        beepTimer = nil
        beepPlayer?.stop()
        beepPlayer = nil
    }

    private func playBeep() {
        guard beepTimer != nil || beepCount == 0 else { return }
        beepCount += 1
        guard beepCount <= beepMaxCount else {
            stopWorkingBeep()
            return
        }
        beepPlayer = try? AVAudioPlayer(data: beepWav)
        beepPlayer?.volume = Chime.beepVolume
        AudioSessionManager.shared.toneStarts()
        beepPlayer?.play()
    }

    func play() {
        playData(wav, volume: 0.7)
    }

    func playHeard() {
        playData(heardWav, volume: 0.6)
    }

    /// The listening is over: the two tones the other way round
    func playEnd() {
        playData(endWav, volume: 0.5)
    }

    /// Camera shutter click – played the moment a photo is taken
    func playShutter() {
        playData(shutterWav, volume: 0.6)
    }

    private func playData(_ data: Data, volume: Float) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.volume = volume
            AudioSessionManager.shared.toneStarts()
            player.play()
            self.player = player
        } catch {
            print("[Chime] Playback failed: \(error)")
        }
    }

    /// 16-bit mono WAV with two short sine tones (G5, D6) and soft edges
    private static func makeWAV(tones: [(frequency: Double, seconds: Double)] = [(784, 0.09), (1175, 0.13)]) -> Data {
        let sampleRate = 44_100.0
        var samples: [Int16] = []
        for tone in tones {
            let count = Int(sampleRate * tone.seconds)
            let fade = Int(sampleRate * 0.012)
            for i in 0..<count {
                let envelope = min(1.0, Double(min(i, count - i)) / Double(fade))
                let value = sin(2 * .pi * tone.frequency * Double(i) / sampleRate) * envelope * 0.45
                samples.append(Int16(value * Double(Int16.max)))
            }
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate) * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        samples.forEach { append($0) }
        return data
    }

    /// Short "click" like a camera shutter: a tiny burst of noise with a fast decay
    private static func makeShutterWAV() -> Data {
        let sampleRate = 44_100.0
        let count = Int(sampleRate * 0.08)
        var samples: [Int16] = []
        var seed: UInt32 = 1
        for i in 0..<count {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Double(Int32(bitPattern: seed)) / Double(Int32.max)
            let decay = exp(-Double(i) / (sampleRate * 0.012))
            let value = noise * decay * 0.5
            samples.append(Int16(max(-1, min(1, value)) * Double(Int16.max)))
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate) * 2); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        samples.forEach { append($0) }
        return data
    }
}

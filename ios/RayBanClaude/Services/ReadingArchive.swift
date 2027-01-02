import AVFoundation

/// Keeps what a reading said: one sound file for the pages of each picture and one note. On the iPhone under
/// Files → this app → 독서 기록; from there `GoogleDriveStore` takes them to Google Drive when the user has signed in.
@MainActor
final class ReadingArchive {
    static let shared = ReadingArchive()

    private struct Running {
        let name: String
        let folder: URL
        let startedAt: Date
        var levels: [ReadingLevel]
        var parts: [ReadingRecordPart] = []
        /// The last part still takes sound and notes
        var isOpen = false
        var recalled: ReadingRecord.Recalled?
    }

    /// The text of the book. Apart from `Running`: it may arrive when the page, or the whole reading, is over already
    struct Book {
        let name: String
        let folder: URL
        let startedAt: Date
    }
    private var sources: [String: [ReadingRecord.Source]] = [:]
    private var lastName = ""
    var book: Book? { running.map { Book(name: $0.name, folder: $0.folder, startedAt: $0.startedAt) } }

    func add(source text: String, pages: [Int], time: Date, to book: Book) {
        guard !text.isEmpty else { return }
        guard sources[book.name] != nil else { return }
        let all = ReadingRecord.adding(.init(time: time, pages: pages, text: text), to: sources[book.name] ?? [])
        sources[book.name] = all
        let content = ReadingRecord.source(startedAt: book.startedAt, all)
        let file = book.folder.appendingPathComponent(ReadingRecord.sourceName(of: book.name))
        do {
            try FileManager.default.createDirectory(at: book.folder, withIntermediateDirectories: true)
            try Data(content.utf8).write(to: file, options: .atomic)
        } catch { print("[Reading] Text not written: \(error)") }
        let work = BackgroundWork()
        work.begin()
        Task {
            await GoogleDriveStore.shared.sync()
            work.end()
        }
    }

    /// Everything that was read in this reading so far
    var text: String { running.flatMap { sources[$0.name] }?.map(\.text).joined(separator: "\n") ?? "" }

    /// The same, picture by picture
    var readPages: [ReadingRecord.Source] { running.flatMap { sources[$0.name] } ?? [] }

    private var running: Running?
    private let writer = ReadingSoundWriter()
    /// Pieces are written one after the other, however long one takes to make
    private var chain: Task<Void, Never>?

    nonisolated static var root: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent(ReadingRecord.folder, isDirectory: true)
    }

    func begin(level: ReadingLevel) {
        end() // switched off and on again in the middle: the sound so far is closed, not lost
        guard let root = Self.root else { return }
        if !hasSwept {
            hasSwept = true
            Self.sweep(root)
        }
        let now = Date()
        let name = ReadingRecord.name(startedAt: now)
        sources = sources.filter { $0.key == lastName }
        sources[name] = []
        lastName = name
        running = Running(name: name, folder: root.appendingPathComponent(name, isDirectory: true), startedAt: now, levels: [level])
    }

    /// Once after every start of the app, before anything is being written
    private var hasSwept = false
    /// The app ended in the middle of a page: its sound file was never closed, cannot be played, and nobody sees it
    private static func sweep(_ root: URL) {
        let files = FileManager.default
        for folder in (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [] {
            for file in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where ReadingSoundWriter.isGrowing(file) { try? files.removeItem(at: file) }
        }
    }

    /// The pages that are being read, and how legible they were
    var pages: [Int] = []
    func note(legibility: String?) {
        guard let current = running, current.isOpen, !current.parts.isEmpty else { return }
        running?.parts[current.parts.count - 1].legibility = legibility
    }

    /// Another level in the middle of the reading
    func change(to level: ReadingLevel) {
        guard running?.levels.last != level else { return }
        running?.levels.append(level)
    }

    /// Something was said to its end
    /// - Parameter wave: its sound; nil = the iPhone's voice said it, then it is made once more for the file
    /// - Parameter pause: silence that was heard in front of it
    func add(_ text: String, wave: Data?, voice: AVSpeechSynthesisVoice?, pace: ReadingPace, pause: TimeInterval) {
        guard let number = openPart(), let running else { return }
        let sound = running.parts[number].sound ?? ReadingRecord.soundName(number + 1, of: running.name, pages: pages)
        self.running?.parts[number].pages = pages
        self.running?.parts[number].sound = sound
        let file = running.folder.appendingPathComponent(sound)
        let writer = self.writer
        let before = self.chain
        chain = Task {
            await before?.value
            if let wave {
                await writer.append(wave: wave, after: pause, to: file)
            } else {
                await writer.append(await AppleVoiceSound.make(text, voice: voice, factor: pace.appleFactor), after: pause + pace.rest, to: file)
            }
        }
    }

    func add(_ notes: [ReadingNote]) {
        guard !notes.isEmpty, let number = openPart() else { return }
        running?.parts[number].notes += notes
        running?.parts[number].pages = pages
    }

    /// At the end of the reading; the note is written once more
    func add(_ recalled: ReadingRecord.Recalled) {
        guard openPart() != nil else { return }
        running?.recalled = recalled
    }

    /// The pages of one picture are over: the sound file is closed, the note is written, both go to Google Drive
    func closePart() {
        guard let current = running, current.isOpen else { return }
        running?.isOpen = false
        let note = ReadingRecord.note(startedAt: current.startedAt, levels: current.levels, parts: current.parts, recalled: current.recalled)
        let file = current.folder.appendingPathComponent(ReadingRecord.noteName(of: current.name))
        let writer = self.writer
        let before = self.chain
        let work = BackgroundWork()
        work.begin()
        chain = Task {
            await before?.value
            await writer.close()
            do { try Data(note.utf8).write(to: file, options: .atomic) } catch { print("[Reading] Note not written: \(error)") }
            await GoogleDriveStore.shared.sync()
            work.end()
        }
    }

    func isWritten() async { await chain?.value }

    func end() {
        closePart()
        running = nil
    }

    /// The folder is made with the first content, so that a reading without a page leaves nothing behind
    private func openPart() -> Int? {
        guard let current = running else { return nil }
        if !current.isOpen {
            do { try FileManager.default.createDirectory(at: current.folder, withIntermediateDirectories: true) } catch {
                print("[Reading] No folder: \(error)")
                return nil
            }
            running?.parts.append(ReadingRecordPart(time: Date()))
            running?.isOpen = true
        }
        return (running?.parts.count ?? 0) - 1
    }
}

/// Writes AAC, about half a megabyte a minute, off the main thread
actor ReadingSoundWriter {
    private var file: AVAudioFile?
    private var place: URL?
    /// Hidden while it grows: an unfinished file can neither be played nor sent
    private static func growing(_ url: URL) -> URL { url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent) }
    static func isGrowing(_ url: URL) -> Bool { url.lastPathComponent.hasPrefix(".") && url.pathExtension == "m4a" }
    private static let rate = 44_100.0
    private static let bitRate = 64_000

    func append(wave: Data, after pause: TimeInterval, to url: URL) {
        guard let buffer = Self.buffer(wave) else { return }
        append([buffer], after: pause, to: url)
    }

    /// The app's own voice brings the rest behind a sentence with it, only longer pauses are added
    func append(_ buffers: [AVAudioPCMBuffer], after pause: TimeInterval, to url: URL) {
        guard !buffers.isEmpty else { return }
        do {
            if file == nil || place != url {
                close()
                file = try AVAudioFile(forWriting: Self.growing(url), settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: Self.rate,
                                                                   AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: Self.bitRate])
                place = url
            }
            guard let file else { return }
            let frames = AVAudioFrameCount(max(0, pause) * file.processingFormat.sampleRate)
            if frames > 0, let silence = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) {
                silence.frameLength = frames
                silence.floatChannelData?[0].update(repeating: 0, count: Int(frames))
                try file.write(from: silence)
            }
            for buffer in buffers {
                if let fitting = Self.converted(buffer, to: file.processingFormat) { try file.write(from: fitting) }
            }
        } catch {
            print("[Reading] Sound not written: \(error)")
        }
    }

    /// Only a closed file can be played
    func close() {
        file = nil
        guard let done = place else { return }
        place = nil
        do { try FileManager.default.moveItem(at: Self.growing(done), to: done) } catch { print("[Reading] Sound not finished: \(error)") }
    }

    /// The app's own voice delivers a 16 bit WAV with one channel (`NaturalVoiceEngine.wave`)
    private static func buffer(_ wave: Data) -> AVAudioPCMBuffer? {
        guard wave.count > waveHead + 2 else { return nil }
        let bytes = [UInt8](wave)
        let rate = (0..<4).reduce(0) { $0 | Int(bytes[waveRate + $1]) << (8 * $1) }
        let count = (bytes.count - waveHead) / 2
        guard rate > 0, let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate), channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        for index in 0..<count {
            let low = UInt16(bytes[waveHead + index * 2]), high = UInt16(bytes[waveHead + index * 2 + 1])
            samples[index] = Float(Int16(bitPattern: high << 8 | low)) / 32_768
        }
        return buffer
    }
    private static let waveHead = 44
    private static let waveRate = 24

    private static func converted(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if buffer.format == format { return buffer }
        let frames = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate) + 64
        guard buffer.frameLength > 0, let converter = AVAudioConverter(from: buffer.format, to: format),
              let result = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        var given = false
        var failure: NSError?
        converter.convert(to: result, error: &failure) { _, status in
            status.pointee = given ? .endOfStream : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        return failure == nil && result.frameLength > 0 ? result : nil
    }
}

/// The iPhone's voice speaks without giving its sound away; for the file it speaks once more, unheard
@MainActor
private enum AppleVoiceSound {
    /// A voice that never reports its end must not hold up the rest
    private static let longest: UInt64 = 20_000_000_000

    static func make(_ text: String, voice: AVSpeechSynthesisVoice?, factor: Float) async -> [AVAudioPCMBuffer] {
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * factor
        let collected = Collected()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            collected.whenDone(done)
            synthesizer.write(utterance) { buffer in collected.take(buffer) }
            Task {
                try? await Task.sleep(nanoseconds: longest)
                collected.finish()
            }
        }
        _ = synthesizer // alive until here
        return collected.buffers
    }

    /// Filled from the synthesizer's own thread
    private final class Collected: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [AVAudioPCMBuffer] = []
        private var waiting: CheckedContinuation<Void, Never>?
        var buffers: [AVAudioPCMBuffer] { lock.lock(); defer { lock.unlock() }; return found }

        func whenDone(_ continuation: CheckedContinuation<Void, Never>) { lock.lock(); waiting = continuation; lock.unlock() }

        func take(_ buffer: AVAudioBuffer) {
            guard let sound = buffer as? AVAudioPCMBuffer, sound.frameLength > 0 else { return finish() } // an empty one is the end
            lock.lock()
            found.append(RecognitionSink.copy(sound) ?? sound)
            lock.unlock()
        }

        func finish() {
            lock.lock()
            let continuation = waiting
            waiting = nil
            lock.unlock()
            continuation?.resume()
        }
    }
}

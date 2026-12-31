import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// The two models the app runs on the iPhone. They used to lie in the install file and made it 300 MB, downloaded again with
/// every new version although they never changed (user, 2027-01-01). Now the iPhone fetches them once and keeps them; a new
/// version installed over the old one finds them again. Pinned by the checksum of every single file.
struct EnginePack: Equatable {
    struct File: Equatable {
        /// Last part of the name in the archive
        let source: String
        let name: String
        let bytes: Int64
        let sha256: String
    }

    enum Kind: String, CaseIterable { case voice, meeting }

    let kind: Kind
    /// Name of its folder: another model gets another name, and only that one is fetched again
    let id: String
    let address: String
    let archiveBytes: Int64
    let files: [File]

    var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    /// Supertonic 3, the same files as `Engine/voice.sh`
    static let voice = EnginePack(
        kind: .voice, id: "supertonic-3-2026-05-11",
        address: "https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2",
        archiveBytes: 128_774_318,
        files: [
            File(source: "duration_predictor.int8.onnx", name: "supertonic-duration.onnx", bytes: 3_700_147,
                 sha256: "c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db"),
            File(source: "text_encoder.int8.onnx", name: "supertonic-text.onnx", bytes: 36_416_150,
                 sha256: "c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff"),
            File(source: "vector_estimator.int8.onnx", name: "supertonic-estimator.onnx", bytes: 78_400_833,
                 sha256: "20cd86fa5c6effedfda0e7cffe5b0569ca401c440a0c3a1d72bf39286c0db3fd"),
            File(source: "vocoder.int8.onnx", name: "supertonic-vocoder.onnx", bytes: 25_991_073,
                 sha256: "e923d60f53f95eb1ce235f1dc33ec56d9c057823c96fa6f8acf98f32b0da6152"),
            File(source: "tts.json", name: "supertonic-tts.json", bytes: 8_253,
                 sha256: "42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09"),
            File(source: "unicode_indexer.bin", name: "supertonic-indexer.bin", bytes: 262_144,
                 sha256: "8402ca48e5189a8950138580b0fff64db6f072f24ac07cd54ba8b2fbb9883b30"),
            File(source: "voice.bin", name: "supertonic-voices.bin", bytes: 517_168,
                 sha256: "67d5209b0ee8ce6c74105ffbe12fe6a7628aea3b4ba2fcb308a4a67938a93ce8"),
        ])

    /// SenseVoice, the same files as `Engine/build.sh`, from the archive without the large model
    static let meeting = EnginePack(
        kind: .meeting, id: "sensevoice-2024-07-17",
        address: "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17.tar.bz2",
        archiveBytes: 163_002_883,
        files: [
            File(source: "model.int8.onnx", name: "sensevoice.int8.onnx", bytes: 239_233_841,
                 sha256: "c71f0ce00bec95b07744e116345e33d8cbbe08cef896382cf907bf4b51a2cd51"),
            File(source: "tokens.txt", name: "sensevoice-tokens.txt", bytes: 315_894,
                 sha256: "f449eb28dc567533d7fa59be34e2abca8784f771850c78a47fb731a31429a1dc"),
        ])

    /// Every file is there in its full length. Quick enough for every start
    func isComplete(in folder: URL) -> Bool {
        files.allSatisfy { file in
            let size = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(file.name).path)[.size] as? NSNumber
            return size?.int64Value == file.bytes
        }
    }

    /// Every byte is right. Reads all of it: only when something looks wrong
    func isGenuine(in folder: URL) -> Bool {
        files.allSatisfy { file in
            guard let handle = try? FileHandle(forReadingFrom: folder.appendingPathComponent(file.name)) else { return false }
            defer { try? handle.close() }
            var digest = SHA256()
            var bytes: Int64 = 0
            while let more = EngineArchive.next(of: handle), !more.isEmpty {
                digest.update(data: more)
                bytes += Int64(more.count)
            }
            return bytes == file.bytes && EngineArchive.text(digest.finalize()) == file.sha256
        }
    }

    // MARK: Room on the iPhone

    /// What stays free for everything else
    static let spareBytes: Int64 = 100_000_000

    /// Room needed until this one is unpacked and its archive is gone
    var bytesOnTheWay: Int64 { bytes + archiveBytes }

    /// Which of the missing ones are fetched now: all at once when there is room for that, otherwise one after the other, because
    /// an archive is only in the way until it is unpacked
    static func startable(_ missing: [EnginePack], free: Int64) -> (now: [EnginePack], shortBy: Int64) {
        guard let first = missing.first else { return ([], 0) }
        if missing.reduce(spareBytes, { $0 + $1.bytesOnTheWay }) <= free { return (missing, 0) }
        let short = first.bytesOnTheWay + spareBytes - free
        return short > 0 ? ([], short) : ([first], 0)
    }
}

/// Unpacks a .tar.bz2 as it is read, takes only the files that are wanted and checks each of them on the way.
enum EngineArchive {
    enum Failure: Error, Equatable { case damaged, noSpace, unreadable }

    private static let step = 1 << 18
    private static let block = 512

    static func next(of handle: FileHandle) -> Data? {
        #if canImport(ObjectiveC)
        return autoreleasepool { try? handle.read(upToCount: step) ?? Data() }
        #else
        return try? handle.read(upToCount: step) ?? Data()
        #endif
    }

    static func text<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    /// - Parameter folder: exists and is empty
    static func unpack(_ archive: URL, _ pack: EnginePack, into folder: URL) throws {
        guard let handle = try? FileHandle(forReadingFrom: archive) else { throw Failure.unreadable }
        defer { try? handle.close() }
        var reader = TarReader(files: pack.files, folder: folder)
        defer { reader.close() }
        var stream = bz_stream()
        guard BZ2_bzDecompressInit(&stream, 0, 0) == BZ_OK else { throw Failure.unreadable }
        defer { BZ2_bzDecompressEnd(&stream) }
        var output = [UInt8](repeating: 0, count: step)
        while !reader.hasAll {
            guard var input = next(of: handle) else { throw Failure.unreadable }
            guard !input.isEmpty else { throw Failure.damaged } // over before everything was there
            let count = input.count
            try input.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
                stream.next_in = raw.baseAddress?.assumingMemoryBound(to: CChar.self)
                stream.avail_in = UInt32(count)
                var goesOn = true
                while goesOn, !reader.hasAll {
                    let result = output.withUnsafeMutableBytes { room -> Int32 in
                        stream.next_out = room.baseAddress?.assumingMemoryBound(to: CChar.self)
                        stream.avail_out = UInt32(room.count)
                        return BZ2_bzDecompress(&stream)
                    }
                    guard result == BZ_OK || result == BZ_STREAM_END else { throw Failure.damaged }
                    let made = output.count - Int(stream.avail_out)
                    if made > 0 { try output.withUnsafeBytes { try reader.take(UnsafeRawBufferPointer(rebasing: $0[..<made])) } }
                    if result == BZ_STREAM_END, !reader.hasAll { throw Failure.damaged }
                    // A full output may leave more behind although all the input was taken
                    goesOn = stream.avail_in > 0 || stream.avail_out == 0
                }
            }
        }
    }

    /// The tar inside, piece by piece
    private struct TarReader {
        let files: [EnginePack.File]
        let folder: URL
        private var header: [UInt8] = []
        private var current: (file: EnginePack.File, handle: FileHandle, digest: SHA256)?
        private var left: Int64 = 0
        private var padding = 0
        private var done: Set<String> = []

        init(files: [EnginePack.File], folder: URL) {
            self.files = files
            self.folder = folder
        }

        var hasAll: Bool { done.count == files.count }

        mutating func close() {
            try? current?.handle.close()
            current = nil
        }

        mutating func take(_ bytes: UnsafeRawBufferPointer) throws {
            var rest = bytes[...]
            while !rest.isEmpty {
                if left > 0 {
                    let part = rest.prefix(Int(min(left, Int64(rest.count))))
                    if current != nil { try write(Data(part)) }
                    left -= Int64(part.count)
                    rest = rest.dropFirst(part.count)
                    if left == 0 { try finishFile() }
                } else if padding > 0 {
                    let part = min(padding, rest.count)
                    padding -= part
                    rest = rest.dropFirst(part)
                } else {
                    let part = rest.prefix(block - header.count)
                    header += part
                    rest = rest.dropFirst(part.count)
                    if header.count == block { try open() }
                }
            }
        }

        private mutating func write(_ data: Data) throws {
            current?.digest.update(data: data)
            do { try current?.handle.write(contentsOf: data) } catch { throw EngineArchive.failure(error) }
        }

        private mutating func open() throws {
            defer { header = [] }
            guard header.contains(where: { $0 != 0 }) else { return } // the end: empty blocks
            guard let size = number(124..<136), size >= 0, isIntact else { throw Failure.damaged }
            let name = String(decoding: header[0..<100].prefix { $0 != 0 }, as: UTF8.self).split(separator: "/").last.map(String.init) ?? ""
            let isFile = header[156] == 0 || header[156] == UInt8(ascii: "0")
            left = size
            padding = Int((Int64(block) - size % Int64(block)) % Int64(block))
            guard isFile, let file = files.first(where: { $0.source == name }), !done.contains(file.name) else { return }
            guard size == file.bytes else { throw Failure.damaged }
            let place = folder.appendingPathComponent(file.name)
            guard FileManager.default.createFile(atPath: place.path, contents: nil, attributes: EngineArchive.attributes) else { throw Failure.noSpace }
            do { current = (file, try FileHandle(forWritingTo: place), SHA256()) } catch { throw EngineArchive.failure(error) }
        }

        private mutating func finishFile() throws {
            guard let (file, handle, digest) = current else { return }
            current = nil
            do {
                try handle.synchronize()
                try handle.close()
            } catch { throw EngineArchive.failure(error) }
            guard EngineArchive.text(digest.finalize()) == file.sha256 else { throw Failure.damaged }
            done.insert(file.name)
        }

        private func number(_ range: Range<Int>) -> Int64? {
            let digits = header[range].drop { $0 == 32 }.prefix { $0 != 0 && $0 != 32 }
            return Int64(String(decoding: digits, as: UTF8.self), radix: 8)
        }

        /// The header's own check sum, counted with eight spaces in its place
        private var isIntact: Bool {
            let sum = header.enumerated().reduce(Int64(0)) { $0 + ((148..<156).contains($1.offset) ? 32 : Int64($1.element)) }
            return number(148..<156) == sum
        }
    }

    /// Readable behind a locked screen, too: a book goes on being read there
    static var attributes: [FileAttributeKey: Any]? {
        #if os(iOS)
        return [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        #else
        return nil
        #endif
    }

    static func failure(_ error: Error) -> Failure {
        let error = error as NSError
        let inner = error.userInfo[NSUnderlyingErrorKey] as? NSError
        let isFull = error.code == CocoaError.Code.fileWriteOutOfSpace.rawValue && error.domain == NSCocoaErrorDomain
            || [error, inner].contains { $0?.domain == NSPOSIXErrorDomain && $0?.code == Int(ENOSPC) }
        return isFull ? .noSpace : .unreadable
    }
}

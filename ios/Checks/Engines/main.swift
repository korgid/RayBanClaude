import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

// Checks for the models the iPhone fetches once (EnginePack.swift, EngineStore.swift), run by the build before the app is
// compiled. `engine-checks <port of server.py> <its folder, writable> [<voice archive> <meeting archive> [<folder> <folder>]]`
// With the real archives they are unpacked as the iPhone does it; the folders hold what the other checks used: both must agree.

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "  ok    \(what)" : "  FAIL  \(what)")
    if !ok { failures += 1 }
}
let port = CommandLine.arguments[1]
let served = URL(fileURLWithPath: CommandLine.arguments[2])
let files = FileManager.default
let scratch = files.temporaryDirectory.appendingPathComponent("engines-\(UUID().uuidString)")

@discardableResult
func run(_ tool: String, _ arguments: [String]) -> String {
    let process = Process(), pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [tool] + arguments
    process.standardOutput = pipe
    try! process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

/// A small archive of the same build as the real ones
func smallPack(_ kind: EnginePack.Kind, _ id: String, how: String) -> EnginePack {
    let place = scratch.appendingPathComponent("made/\(id)/folder")
    try! files.createDirectory(at: place, withIntermediateDirectories: true)
    var random = SystemRandomNumberGenerator()
    let contents: [(String, Int)] = [("README.md", 700), ("model.bin", 3_000_001), ("tokens.txt", 512), ("last.json", 77)]
    let made: [EnginePack.File] = contents.map { name, count in
        let data = Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &random) })
        try! data.write(to: place.appendingPathComponent(name))
        var digest = SHA256()
        digest.update(data: data)
        return .init(source: name, name: "own-" + name, bytes: Int64(count), sha256: EngineArchive.text(digest.finalize()))
    }
    let archive = served.appendingPathComponent(id)
    run("tar", ["cjf", archive.path, "-C", place.deletingLastPathComponent().path, "folder"])
    let bytes = (try! files.attributesOfItem(atPath: archive.path)[.size] as! NSNumber).int64Value
    return EnginePack(kind: kind, id: id, address: "http://127.0.0.1:\(port)/\(how)/\(id)", archiveBytes: bytes, files: Array(made.dropFirst()))
}

func wait(_ seconds: TimeInterval, until done: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while !done(), Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
    return done()
}
func requests(_ path: String) -> Int {
    Int(run("curl", ["-s", "--noproxy", "127.0.0.1", "http://127.0.0.1:\(port)/count/\(path)"])) ?? -1
}

func store(_ packs: [EnginePack], in folder: URL, free: @escaping () -> Int64 = { .max / 4 }) -> EngineStore {
    var setup = EngineStore.Setup()
    setup.packs = packs
    setup.folder = folder
    setup.backgroundID = nil
    setup.freeSpace = { _ in free() }
    setup.pauses = [0.1, 0.1, 0.1, 0.1]
    setup.settle = 0.05
    return EngineStore(setup: setup)
}

print("1. Room on the iPhone")
let both = [EnginePack.voice, EnginePack.meeting]
let needed = both.reduce(EnginePack.spareBytes) { $0 + $1.bytesOnTheWay }
check(EnginePack.startable(both, free: needed).now.count == 2, "enough for both: both at once")
check(EnginePack.startable(both, free: needed - 1).now == [.voice], "not quite: the voice first, the other one when its archive is gone")
let little = EnginePack.startable(both, free: 200_000_000)
check(little.now.isEmpty && little.shortBy == EnginePack.voice.bytesOnTheWay + EnginePack.spareBytes - 200_000_000, "too little: nothing, and how much is missing")
check(EnginePack.startable([], free: 0).now.isEmpty && EnginePack.startable([], free: 0).shortBy == 0, "nothing missing: nothing to do")

print("2. A normal download, and the next version over it")
do {
    let folder = scratch.appendingPathComponent("a")
    let packs = [smallPack(.voice, "v1", how: "ok"), smallPack(.meeting, "m1", how: "slow")]
    let first = store(packs, in: folder)
    var arrived: [EnginePack.Kind: String] = [:]
    var seen: Set<Int> = []
    var held = 0, letGo = 0
    first.keepAlive = { held += 1; return { letGo += 1 } }
    first.onReady = { kind, folder, isNew in if isNew { arrived[kind] = folder } }
    first.onChange = { seen.insert(first.percent) }
    first.start()
    check(!first.isReady(.voice) && !first.isDone, "not ready before it is there")
    check(wait(20) { first.isDone }, "both arrive")
    check(arrived.count == 2 && packs.allSatisfy { $0.isGenuine(in: URL(fileURLWithPath: arrived[$0.kind] ?? "/")) }, "every byte is right")
    check(seen.count > 5 && first.percent == 100, "it says how far it is (\(seen.count) steps)")
    check(wait(2) { held == 2 && letGo == 2 }, "the app is kept running while it unpacks, and let go afterwards")
    check(Set((try? files.contentsOfDirectory(atPath: folder.path)) ?? []) == ["v1", "m1"], "no archive and no half folder left")

    let before = requests("ok/v1")
    let second = store(packs, in: folder)
    var at = 0
    second.onReady = { _, _, isNew in if !isNew { at += 1 } }
    second.start()
    check(second.isDone && at == 2, "a new version of the app finds both at once")
    _ = wait(0.5) { false }
    check(requests("ok/v1") == before && before == 1, "and downloads nothing")

    let newer = [smallPack(.voice, "v2", how: "ok"), packs[1]]
    let third = store(newer, in: folder)
    third.start()
    check(third.isReady(.meeting) && !third.isReady(.voice), "another voice in a later version: only that one is missing")
    check(wait(10) { third.isDone }, "and only that one is fetched")
    check(Set((try? files.contentsOfDirectory(atPath: folder.path)) ?? []) == ["v2", "m1"], "the old voice is cleared away")
    check(requests("slow/m1") == 1, "the other one is not touched")

    print("3. A file on the iPhone is damaged")
    let model = folder.appendingPathComponent("m1/own-model.bin")
    var data = try! Data(contentsOf: model)
    data[1_000_000] ^= 255
    try! data.write(to: model)
    let calm = store(newer, in: folder)
    calm.start(suspects: [.voice])
    check(calm.states[.voice] == .checking && calm.isReady(.meeting), "the app ended while opening the voice: it is looked at first")
    check(wait(5) { calm.isReady(.voice) } && requests("ok/v2") == 1, "nothing wrong with it: used again, nothing fetched")
    calm.verify(.meeting)
    check(calm.states[.meeting] == .checking, "the meeting's model could not be opened: looked at")
    check(wait(1) { calm.states[.meeting] != .checking } && !calm.isReady(.meeting), "one wrong byte is found")
    check(wait(20) { calm.isDone } && packs[1].isGenuine(in: folder.appendingPathComponent("m1")), "and it is fetched again")
    try! files.removeItem(at: folder.appendingPathComponent("v2/own-tokens.txt"))
    let missing = store(newer, in: folder)
    missing.start()
    check(!missing.isReady(.voice) && missing.isReady(.meeting), "a file is missing: not ready")
    check(wait(10) { missing.isDone }, "fetched again")
    let whole = store(newer, in: folder)
    whole.start()
    try! data.write(to: model)
    whole.verify(.meeting)
    check(wait(20) { whole.states[.meeting] != .checking && whole.isDone } && packs[1].isGenuine(in: folder.appendingPathComponent("m1")), "damage found when everything seemed to be there: the download begins then")
}

print("4. The internet behaves badly")
do {
    func one(_ how: String, seconds: TimeInterval = 20) -> (EngineStore, URL, EnginePack) {
        let pack = smallPack(.voice, "x-\(how)", how: how), folder = scratch.appendingPathComponent("net-\(how)")
        let store = store([pack], in: folder)
        store.start()
        _ = wait(seconds) { store.isDone || store.states[.voice] == .failed }
        return (store, folder, pack)
    }
    let broken = one("break")
    check(broken.0.isDone && broken.2.isGenuine(in: broken.1.appendingPathComponent(broken.2.id)), "the connection ends twice: complete in the end")
    #if canImport(Darwin)
    check(requests("resumed/x-break") > 0, "and it went on where it had stopped (\(requests("resumed/x-break")) times)")
    #endif
    let page = one("page")
    check(page.0.isDone && requests("page/x-page") == 3, "a page with an error is not taken for the model")
    let once = one("bad1")
    check(once.0.isDone && requests("bad1/x-bad1") == 2, "one wrong byte on the way: fetched again")
    let always = one("bad")
    check(always.0.states[.voice] == .failed && requests("bad/x-bad") == 3, "always damaged: three times, then it stops instead of using up data")
    check(((try? files.contentsOfDirectory(atPath: always.1.path)) ?? ["?"]).isEmpty, "nothing damaged is kept")
    always.0.revive()
    _ = wait(0.5) { false }
    check(always.0.states[.voice] == .failed && requests("bad/x-bad") == 3, "opening the app again does not fetch it once more")
    let never = one("never")
    check(never.0.states[.voice] == .failed && requests("never/x-never") == 5, "no answer: it stops after its tries")
    never.0.revive()
    check(never.0.states[.voice] == .loading(percent: 0), "the app is opened again: it tries again")
    check(wait(10) { never.0.states[.voice] == .failed }, "and stops again")
    never.0.tryAgain()
    check(wait(1) { requests("never/x-never") > 10 }, "the button does the same")
    let gone = smallPack(.voice, "x-gone", how: "ok")
    let away = store([EnginePack(kind: .voice, id: gone.id, address: "http://127.0.0.1:9/x", archiveBytes: gone.archiveBytes, files: gone.files)], in: scratch.appendingPathComponent("net-gone"))
    away.start()
    #if canImport(Darwin)
    check(wait(5) { if case .failed? = away.states[.voice] { return true }; if case .loading? = away.states[.voice] { return true }; return false }, "no server at all: it waits or stops, nothing else happens")
    #else
    check(wait(5) { away.states[.voice] == .failed }, "no server at all: it stops")
    check(away.fetchesItself && away.problem != nil, "iOS's own download never brought anything: the app tried it itself, and says why (\(away.problem ?? "-"))")
    #endif
}

print("5. While it is running")
do {
    let packs = [smallPack(.voice, "v5", how: "slow"), smallPack(.meeting, "m5", how: "ok")], folder = scratch.appendingPathComponent("run")
    let running = store(packs, in: folder)
    running.start()
    check(wait(5) { if case .loading(let percent)? = running.states[.voice] { return percent > 5 }; return false }, "on its way")
    running.revive()
    running.revive()
    _ = wait(0.3) { false }
    check(requests("slow/v5") == 1, "opening the app again and again does not begin a second download")
    running.useMobileData()
    check(running.mayUseMobileData && wait(20) { running.isDone }, "mobile data allowed in the middle: it arrives")
    check(requests("slow/v5") == 2, "begun anew exactly once")

    let stopped = scratch.appendingPathComponent("stopped")
    try! files.createDirectory(at: stopped.appendingPathComponent("m5.new"), withIntermediateDirectories: true)
    try! Data(count: 10).write(to: stopped.appendingPathComponent("m5.new/own-model.bin"))
    try! files.copyItem(at: served.appendingPathComponent("m5"), to: stopped.appendingPathComponent("m5.archive"))
    let fetched = requests("ok/m5")
    let after = store([packs[1]], in: stopped)
    after.start()
    check(wait(5) { after.isDone } && requests("ok/m5") == fetched, "the app was ended while unpacking: unpacked again, not fetched again")
    check(((try? files.contentsOfDirectory(atPath: stopped.path)) ?? []) == ["m5"], "and nothing is left behind")
}

print("6. The iPhone is full")
do {
    let packs = [smallPack(.voice, "v6", how: "ok"), smallPack(.meeting, "m6", how: "ok")], folder = scratch.appendingPathComponent("full")
    var free: Int64 = 50_000_000
    let full = store(packs, in: folder, free: { free })
    full.start()
    check(wait(2) { if case .noSpace(let bytes)? = full.states[.voice] { return bytes > 50_000_000 }; return false }, "it says how much is missing")
    check(requests("ok/v6") == 0, "and downloads nothing it could not keep")
    free = EnginePack.spareBytes + packs.map(\.bytesOnTheWay).max()!
    full.revive()
    check(wait(10) { full.isDone }, "room was made and the app opened again: one after the other")
}

if CommandLine.arguments.count >= 5 {
    print("7. The real models, unpacked as on the iPhone")
    for (index, pack) in both.enumerated() {
        let archive = URL(fileURLWithPath: CommandLine.arguments[3 + index]), folder = scratch.appendingPathComponent("real-\(index)")
        try! files.createDirectory(at: folder, withIntermediateDirectories: true)
        let size = (try? files.attributesOfItem(atPath: archive.path)[.size] as? NSNumber)?.int64Value
        check(size == pack.archiveBytes, "\(pack.kind): the archive has the length the app expects")
        let start = Date()
        do { try EngineArchive.unpack(archive, pack, into: folder) } catch { check(false, "\(pack.kind): \(error)") }
        check(pack.isComplete(in: folder) && pack.isGenuine(in: folder), "\(pack.kind): every file is the pinned one (\(Int(Date().timeIntervalSince(start))) s)")
        if CommandLine.arguments.count >= 7 {
            check(pack.isGenuine(in: URL(fileURLWithPath: CommandLine.arguments[5 + index])), "\(pack.kind): the same files the other checks ran with")
        }
        // Cut off in the middle
        let half = scratch.appendingPathComponent("half-\(index)"), handle = try! FileHandle(forReadingFrom: archive)
        try! handle.read(upToCount: 20_000_000)!.write(to: half)
        try! files.removeItem(at: folder)
        try! files.createDirectory(at: folder, withIntermediateDirectories: true)
        var failure: EngineArchive.Failure?
        do { try EngineArchive.unpack(half, pack, into: folder) } catch { failure = error as? EngineArchive.Failure }
        check(failure == .damaged && !pack.isComplete(in: folder), "\(pack.kind): half an archive is refused")
        try? files.removeItem(at: folder)
    }
}

try? files.removeItem(at: scratch)
print(failures == 0 ? "All engine download checks passed" : "\(failures) engine download checks FAILED")
exit(failures == 0 ? 0 : 1)

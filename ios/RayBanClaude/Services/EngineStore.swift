import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(Network)
import Network
#endif

/// Fetches the two models once, keeps them in the app's own folder and says how far it is. A new version installed over the
/// old one finds them there. Everything here happens on the main thread, only the unpacking and checking does not.
/// The download belongs to iOS (background session): it goes on behind a locked screen and is picked up after a break.
final class EngineStore: NSObject, @unchecked Sendable {
    enum State: Equatable {
        /// Looked at byte by byte, because the app ended while opening it
        case checking
        case ready
        /// Its turn comes after the other one
        case queued
        case loading(percent: Int)
        case unpacking
        case noSpace(missingBytes: Int64)
        case failed
    }

    struct Setup {
        var packs = [EnginePack.voice, EnginePack.meeting]
        var folder = EngineStore.standardFolder
        /// nil: only a session of the app itself (checks)
        var backgroundID: String? = "com.raybanclaude.engines"
        var freeSpace: (URL) -> Int64 = EngineStore.freeBytes
        /// Seconds before the next try, one after the other; after the last one it waits until the app is opened again
        var pauses: [TimeInterval] = [2, 5, 15, 30, 60, 120]
        /// iOS may let a background download wait for no reason one can see: after so long without a byte the app fetches it itself
        var patience: TimeInterval = 60
        /// Time for what iOS finished while the app was away to be reported, before anything is begun
        var settle: TimeInterval = 1
    }

    private let setup: Setup
    private(set) var states: [EnginePack.Kind: State] = [:]
    /// Something changed. On the main thread
    var onChange: (() -> Void)?
    /// A model is there: its folder, and whether it has just been fetched. On the main thread; again after `verify`
    var onReady: ((EnginePack.Kind, String, Bool) -> Void)?
    /// Called before the unpacking; what it returns is called afterwards (keeps the app running that long)
    var keepAlive: () -> () -> Void = { {} }
    /// Is the app in front? Only then can silence of the download mean anything
    var isInFront: () -> Bool = { true }

    /// Also over mobile data. Only the user decides that, and only for this download
    private(set) var mayUseMobileData = false
    enum Connection { case wifi, mobile, none }
    private(set) var network = Connection.wifi
    /// Nothing comes in, because there is no Wi-Fi
    var waitsForWifi: Bool { network == .none || (network == .mobile && !mayUseMobileData) }

    private var tasks: [EnginePack.Kind: (task: URLSessionDownloadTask, session: URLSession)] = [:]
    private var resumeData: [EnginePack.Kind: Data] = [:]
    private var failures: [EnginePack.Kind: Int] = [:]
    private var damages: [EnginePack.Kind: Int] = [:]
    private var lastByteAt: [EnginePack.Kind: Date] = [:]
    private var retries: [EnginePack.Kind: Int] = [:]
    private(set) var fetchesItself = false
    /// iOS's background download has brought something at least once
    private var hasComeIn = false
    /// What went wrong the last time, in the words of iOS: shown with the button, so that a picture of the screen tells it
    private(set) var problem: String?
    private static let missesInBackground = 2
    private var hasBegun = false
    private var isConnecting = false
    private var isWatching = false
    private var settled = false
    private let work = DispatchQueue(label: "engines", qos: .userInitiated)
    private static let maxDamages = 3

    init(setup: Setup = Setup()) {
        self.setup = setup
        super.init()
    }

    // MARK: Where

    static var standardFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Engines", isDirectory: true)
    }

    private static func freeBytes(at folder: URL) -> Int64 {
        #if canImport(Darwin)
        let values = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let free = values?.volumeAvailableCapacityForImportantUsage, free > 0 { return free }
        #endif
        let free = try? FileManager.default.attributesOfFileSystem(forPath: folder.path)[.systemFreeSize] as? NSNumber
        return free?.int64Value ?? .max // not known: try it, a full disk is noticed while writing
    }

    private func home(of pack: EnginePack) -> URL { setup.folder.appendingPathComponent(pack.id, isDirectory: true) }
    private func archive(of pack: EnginePack) -> URL { setup.folder.appendingPathComponent(pack.id + ".archive") }
    private func bench(of pack: EnginePack) -> URL { setup.folder.appendingPathComponent(pack.id + ".new", isDirectory: true) }
    private func pack(_ kind: EnginePack.Kind) -> EnginePack? { setup.packs.first { $0.kind == kind } }

    // MARK: What the app asks

    func isReady(_ kind: EnginePack.Kind) -> Bool { states[kind] == .ready }
    var isDone: Bool { setup.packs.allSatisfy { isReady($0.kind) } }

    /// Of everything that is not there yet, weighed by its size
    var percent: Int {
        let missing = setup.packs.filter { !isReady($0.kind) }
        let whole = missing.reduce(0) { $0 + $1.archiveBytes }
        guard whole > 0 else { return 100 }
        return Int(missing.reduce(0) { $0 + $1.archiveBytes * Int64(share(states[$1.kind])) } / whole)
    }
    private func share(_ state: State?) -> Int {
        if case .loading(let percent)? = state { return percent }
        return state == .unpacking ? 100 : 0
    }

    // MARK: Beginning

    /// - Parameter suspects: the app ended while it opened these. A damaged file does that every time, so they are read once
    ///   before they are used again
    func start(suspects: Set<EnginePack.Kind> = []) {
        guard !hasBegun else { return }
        hasBegun = true
        prepareFolder()
        for pack in setup.packs {
            guard pack.isComplete(in: home(of: pack)) else {
                states[pack.kind] = .queued
                continue
            }
            if suspects.contains(pack.kind) { verify(pack.kind) } else { arrived(pack) }
        }
        onChange?()
        if isDone { tidy() } else { connect() }
    }

    /// Only when something has to be fetched: with everything there no connection is ever made
    private func connect() {
        guard !isConnecting else { return }
        isConnecting = true
        watchNetwork()
        session.getAllTasks { [weak self] running in
            DispatchQueue.main.async {
                guard let self else { return }
                self.takeOver(running)
                // What was finished in the meantime is told right after the session was made
                DispatchQueue.main.asyncAfter(deadline: .now() + self.setup.settle) {
                    self.settled = true
                    self.goOn()
                }
            }
        }
        watchPatience()
    }

    private func prepareFolder() {
        try? FileManager.default.createDirectory(at: setup.folder, withIntermediateDirectories: true, attributes: EngineArchive.attributes)
        #if canImport(Darwin)
        // Can be fetched again at any time: no place in the iCloud backup
        var folder = setup.folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        #endif
    }

    /// Models of an older version, and what a stopped unpacking left behind
    private func tidy() {
        let kept = Set(setup.packs.map(\.id))
        let found = (try? FileManager.default.contentsOfDirectory(atPath: setup.folder.path)) ?? []
        found.filter { !kept.contains($0) }.forEach { try? FileManager.default.removeItem(at: setup.folder.appendingPathComponent($0)) }
    }

    private func arrived(_ pack: EnginePack, isNew: Bool = false) {
        states[pack.kind] = .ready
        onReady?(pack.kind, home(of: pack).path, isNew)
    }

    /// The app could not open it although it is there: read every byte, and fetch it again if one is wrong
    func verify(_ kind: EnginePack.Kind) {
        guard let pack = pack(kind), states[kind] != .checking, states[kind] == nil || states[kind] == .ready else { return }
        states[kind] = .checking
        onChange?()
        let home = home(of: pack)
        work.async { [weak self] in
            let genuine = pack.isGenuine(in: home)
            if !genuine { try? FileManager.default.removeItem(at: home) }
            DispatchQueue.main.async {
                guard let self else { return }
                if genuine { self.arrived(pack) } else {
                    self.states[kind] = .queued
                    self.connect()
                    self.goOn()
                    self.watchPatience()
                }
                self.onChange?()
            }
        }
    }

    // MARK: Going on

    /// The app is in front again, or the user wants to try again: all that has come to a stop begins anew
    func revive() {
        guard hasBegun, !isDone else { return }
        // What arrives damaged every time is only fetched again when the user asks for it
        for pack in setup.packs where tasks[pack.kind] == nil && damages[pack.kind] ?? 0 < Self.maxDamages {
            switch states[pack.kind] {
            case .failed, .noSpace, .queued:
                failures[pack.kind] = 0
                states[pack.kind] = .queued
            default: break
            }
        }
        goOn()
    }

    /// Button: from the beginning, and this time by the app itself
    func tryAgain() {
        damages = [:]
        fetchesItself = true
        dropTasks()
        revive()
    }

    /// Button. What has been fetched over Wi-Fi so far has to be fetched again: iOS lets nobody change a running download
    func useMobileData() {
        guard !mayUseMobileData else { return }
        mayUseMobileData = true
        dropTasks()
        revive()
    }

    private func dropTasks() {
        for (kind, running) in tasks {
            running.task.cancel()
            states[kind] = .queued
        }
        tasks = [:]
        resumeData = [:]
    }

    private func goOn() {
        guard settled else { return }
        let missing = setup.packs.filter { !isReady($0.kind) && states[$0.kind] != .checking }
        let idle = missing.filter { tasks[$0.kind] == nil && states[$0.kind] == .queued }
        for pack in idle where FileManager.default.fileExists(atPath: archive(of: pack).path) { unpack(pack) }
        let waiting = idle.filter { states[$0.kind] == .queued }
        // Room that the running ones still need is not free
        let taken = missing.filter { pack in !waiting.contains { $0.kind == pack.kind } }.reduce(Int64(0)) { sum, pack in
            switch states[pack.kind] {
            case .loading, .unpacking: return sum + pack.bytesOnTheWay
            default: return sum
            }
        }
        let (now, short) = EnginePack.startable(waiting, free: setup.freeSpace(setup.folder) - taken)
        now.forEach(fetch)
        // Another one still running makes room when it is unpacked: only then is it certain that there is too little
        if short > 0, taken == 0 { waiting.forEach { states[$0.kind] = .noSpace(missingBytes: short) } }
        onChange?()
    }

    // MARK: Fetching

    /// Its events come on the main thread
    private lazy var session: URLSession = {
        guard let id = setup.backgroundID else { return ownSession }
        #if canImport(Darwin)
        let configuration = URLSessionConfiguration.background(withIdentifier: id)
        configuration.isDiscretionary = false
        // Not woken for it: what is finished is taken over when the app is opened the next time
        configuration.sessionSendsLaunchEvents = false
        return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        #else
        return ownSession
        #endif
    }()

    private lazy var ownSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        #if canImport(Darwin)
        configuration.waitsForConnectivity = true
        #endif
        return URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    }()

    private func takeOver(_ running: [URLSessionTask]) {
        for task in running {
            guard let task = task as? URLSessionDownloadTask, let pack = setup.packs.first(where: { $0.id == task.taskDescription }),
                  !isReady(pack.kind), tasks[pack.kind] == nil, task.state == .running || task.state == .suspended else {
                task.cancel()
                continue
            }
            tasks[pack.kind] = (task, session)
            lastByteAt[pack.kind] = Date()
            let whole = max(task.countOfBytesExpectedToReceive, pack.archiveBytes)
            states[pack.kind] = .loading(percent: Int(task.countOfBytesReceived * 100 / whole))
            if task.state == .suspended { task.resume() }
        }
        onChange?()
    }

    private func fetch(_ pack: EnginePack) {
        guard let address = URL(string: pack.address), tasks[pack.kind] == nil else { return }
        let session = fetchesItself ? ownSession : self.session
        var request = URLRequest(url: address)
        request.allowsCellularAccess = mayUseMobileData
        let kept = resumeData.removeValue(forKey: pack.kind)
        let task = kept.map { session.downloadTask(withResumeData: $0) } ?? session.downloadTask(with: request)
        task.taskDescription = pack.id
        tasks[pack.kind] = (task, session)
        lastByteAt[pack.kind] = Date()
        states[pack.kind] = .loading(percent: 0)
        task.resume()
    }

    private func stumbled(_ pack: EnginePack) {
        let count = (failures[pack.kind] ?? 0) + 1
        failures[pack.kind] = count
        guard count <= setup.pauses.count else {
            states[pack.kind] = .failed
            onChange?()
            return
        }
        // iOS refuses its background download every time although there is a network (seen on a simulated iPhone): the app
        // fetches it itself then, instead of trying the same way to the end
        if count >= Self.missesInBackground, !hasComeIn, !waitsForWifi { fetchesItself = true }
        states[pack.kind] = .queued
        // Not before its pause is over, and only if nothing else has begun it since
        let ticket = (retries[pack.kind] ?? 0) + 1
        retries[pack.kind] = ticket
        DispatchQueue.main.asyncAfter(deadline: .now() + setup.pauses[count - 1]) { [weak self] in
            guard let self, self.retries[pack.kind] == ticket else { return }
            self.goOn()
        }
        onChange?()
    }

    /// Nothing for a long time although there is a network: the app takes the download into its own hands
    private func watchPatience() {
        guard !isWatching else { return }
        isWatching = true
        DispatchQueue.main.asyncAfter(deadline: .now() + setup.patience / 4) { [weak self] in
            guard let self else { return }
            self.isWatching = false
            guard !self.isDone else { return }
            let quiet = self.tasks.keys.contains { Date().timeIntervalSince(self.lastByteAt[$0] ?? Date()) > self.setup.patience }
            if !self.isInFront() || self.waitsForWifi {
                self.tasks.keys.forEach { self.lastByteAt[$0] = Date() } // that time does not count
            } else if quiet, !self.fetchesItself {
                self.fetchesItself = true
                self.dropTasks()
                self.goOn()
            }
            self.watchPatience()
        }
    }

    // MARK: Unpacking

    private func unpack(_ pack: EnginePack) {
        states[pack.kind] = .unpacking
        onChange?()
        let done = keepAlive()
        let (archive, bench, home) = (archive(of: pack), bench(of: pack), home(of: pack))
        work.async { [weak self] in
            let files = FileManager.default
            var failure: EngineArchive.Failure?
            do {
                try? files.removeItem(at: bench)
                try files.createDirectory(at: bench, withIntermediateDirectories: true, attributes: EngineArchive.attributes)
                try EngineArchive.unpack(archive, pack, into: bench)
                try? files.removeItem(at: home)
                // In one step: a half finished folder never has the right name
                try files.moveItem(at: bench, to: home)
            } catch let error as EngineArchive.Failure { failure = error } catch { failure = EngineArchive.failure(error) }
            try? files.removeItem(at: bench)
            // Too little room: what was fetched stays, unpacking it is tried again later
            if failure != .noSpace { try? files.removeItem(at: archive) }
            let result = failure
            DispatchQueue.main.async {
                self?.unpacked(pack, result)
                done()
            }
        }
    }

    private func unpacked(_ pack: EnginePack, _ failure: EngineArchive.Failure?) {
        switch failure {
        case nil:
            failures[pack.kind] = 0
            arrived(pack, isNew: true)
            if isDone { tidy() } else { goOn() }
        case .noSpace?:
            states[pack.kind] = .noSpace(missingBytes: max(pack.bytes + EnginePack.spareBytes - setup.freeSpace(setup.folder), EnginePack.spareBytes))
        default:
            damages[pack.kind] = (damages[pack.kind] ?? 0) + 1
            // The same damage again and again would only use up the user's data
            if damages[pack.kind] ?? 0 >= Self.maxDamages { states[pack.kind] = .failed } else { stumbled(pack) }
        }
        onChange?()
    }

    // MARK: Network

    #if canImport(Network)
    private let monitor = NWPathMonitor()
    #endif

    private func watchNetwork() {
        #if canImport(Network)
        monitor.pathUpdateHandler = { [weak self] path in
            let now: Connection = path.status != .satisfied ? .none
                : path.usesInterfaceType(.cellular) && !path.usesInterfaceType(.wifi) ? .mobile : .wifi
            DispatchQueue.main.async {
                guard let self else { return }
                guard now != self.network else { return }
                self.network = now
                if !self.waitsForWifi { self.revive() }
                self.onChange?()
            }
        }
        monitor.start(queue: .main)
        #endif
    }
}

extension EngineStore: URLSessionDownloadDelegate {
    private func pack(of task: URLSessionTask) -> EnginePack? { setup.packs.first { $0.id == task.taskDescription } }

    private static func named(_ error: Error) -> String { "\((error as NSError).domain) \((error as NSError).code)" }

    /// A task that was replaced has nothing to say any more; one from before the app was started has
    private func counts(_ task: URLSessionTask, of session: URLSession, _ pack: EnginePack) -> Bool {
        guard let current = tasks[pack.kind] else { return !settled }
        return current.session === session && current.task.taskIdentifier == task.taskIdentifier
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let pack = pack(of: downloadTask), tasks[pack.kind] != nil, counts(downloadTask, of: session, pack) else { return }
        lastByteAt[pack.kind] = Date()
        hasComeIn = true
        let state = State.loading(percent: Int(min(100, totalBytesWritten * 100 / max(totalBytesExpectedToWrite, pack.archiveBytes))))
        guard states[pack.kind] != state else { return }
        states[pack.kind] = state
        onChange?()
    }

    /// The file is gone when this returns: it has to be moved now
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let pack = pack(of: downloadTask), counts(downloadTask, of: session, pack), !isReady(pack.kind) else { return }
        let code = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let size = (try? FileManager.default.attributesOfItem(atPath: location.path)[.size] as? NSNumber)?.int64Value
        // A page that says something went wrong is no model. `didCompleteWithError` finds no archive and tries again
        guard (200...206).contains(code), size == pack.archiveBytes else {
            problem = "HTTP \(code), \(size ?? 0) bytes"
            return
        }
        let place = archive(of: pack)
        try? FileManager.default.removeItem(at: place)
        do { try FileManager.default.moveItem(at: location, to: place) } catch {
            // The folder may be missing: without it nothing could ever be kept
            prepareFolder()
            do { try FileManager.default.moveItem(at: location, to: place) } catch { problem = Self.named(error) }
        }
        #if os(iOS)
        if let attributes = EngineArchive.attributes { try? FileManager.default.setAttributes(attributes, ofItemAtPath: place.path) }
        #endif
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let pack = pack(of: task), counts(task, of: session, pack), !isReady(pack.kind) else { return }
        let isOld = tasks[pack.kind] == nil
        tasks[pack.kind] = nil
        if let error { problem = Self.named(error) }
        #if canImport(Darwin)
        if let error { resumeData[pack.kind] = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data }
        #endif
        if FileManager.default.fileExists(atPath: archive(of: pack).path) {
            states[pack.kind] = .queued
            goOn()
        } else if !isOld {
            stumbled(pack)
        }
    }
}

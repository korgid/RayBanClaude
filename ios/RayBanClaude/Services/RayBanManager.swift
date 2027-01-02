import Foundation
import Combine
import UIKit
import MWDATCore
import MWDATCamera
import MWDATInputs

/// Glasses gestures the app understands (translated from `MWDATInputs.InputEvent`)
enum GlassesGesture: Equatable {
    /// Double tap on the touchpad (or action button): listen immediately, without a wake word
    case listen
    /// Capture button pressed briefly: take a photo and ask “What do you see?”
    case photo
    /// Back gesture: cancel the answer or listening (real glasses don't deliver it yet, according to Meta)
    case cancel
    /// Four quick taps: toggle power save (wake the app, or put it to sleep)
    case quadTap
}

/// Camera and gestures of the Ray-Ban Meta (Gen 1 and Gen 2) via the Meta Wearables DAT SDK 1.x.
///
/// As with Meta AI, the glasses do NOT film constantly: they are only “ready”. The device session stays
/// open so that touchpad and capture button events arrive (experimental module `MWDATInputs`) – the
/// camera, however, only starts for a photo (camera → stream → photo) and switches off again after a short
/// grace period. If gestures are turned off, the session ends together with the camera.
///
/// Flow according to the SDK: registration → camera permission → start DeviceSession →
/// wait for `.started` → attach inputs · per photo: add camera → audio (HFP) → stream.
@MainActor
final class RayBanManager: NSObject, ObservableObject, FrameSource {

    // MARK: FrameSource

    @Published private(set) var latestFrame: Data?
    @Published private(set) var latestImage: UIImage?
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var connectionStatus: FrameSourceStatus = .disconnected
    @Published private(set) var frameCount: Int = 0
    let sourceType: FrameSourceType = .rayBan

    // MARK: Device status

    @Published private(set) var glassesName: String = tr("Not connected", "연결 안 됨")
    @Published private(set) var deviceModel: String?
    @Published private(set) var batteryLevel: Int?
    @Published private(set) var hingesOpen: Bool?
    @Published private(set) var hasActiveDevice: Bool = false
    @Published private(set) var isRegistered: Bool = false
    @Published private(set) var registrationLabel: String = tr("Not registered", "등록 안 됨")
    @Published private(set) var updateHint: String?

    // MARK: Gestures

    /// Touchpad and capture button events are currently reaching the app
    @Published private(set) var gesturesActive: Bool = false
    /// Why gestures don't work (e.g. not enabled)
    @Published private(set) var gestureHint: String?
    /// Recognized gesture – the flow controller decides what happens
    var onGesture: ((GlassesGesture) -> Void)?
    /// Gestures on: session stays open. Off (default): session only for the photo (as before gestures).
    var gesturesEnabled = false {
        didSet {
            guard gesturesEnabled != oldValue else { return }
            gesturesEnabledChanged()
        }
    }

    // MARK: SDK objects

    private var deviceSession: DeviceSession?
    private var camera: Camera?
    private var inputs: Inputs?
    private let sessionTokens = ListenerTokenBag()
    private let streamTokens = ListenerTokenBag()
    private let inputsTokens = ListenerTokenBag()
    private let deviceTokens = ListenerTokenBag()
    private var registrationTask: Task<Void, Never>?
    /// Camera start for a photo
    private var startTask: Task<Void, Never>?
    /// Session setup – concurrent callers wait for the same setup
    private var sessionTask: Task<DeviceSession?, Never>?
    private var sessionAttempt = 0
    private var sessionRetryTask: Task<Void, Never>?
    private var inputsDrain: Task<Void, Never>?
    private var inputsAttachTask: Task<Void, Never>?
    private nonisolated let gate = FrameGate()
    private var photoWaiter: CheckedContinuation<Data?, Never>?
    /// Glasses are selected as the image source and ready (camera only starts on demand)
    private var isArmed = false
    /// Released before the app is suspended – don't reopen a session on its own
    private var isSuspended = false
    private var idleStopTask: Task<Void, Never>?
    /// Audio (HFP) has been set up once and had time to settle
    private var audioSettled = false

    // MARK: Session and gesture state

    private var sessionStartedAt: Date = .distantPast
    /// Tapped the touchpad once → session paused (system gesture)
    private var sessionPaused = false
    /// A camera has already run on this session – a restart can fail according to Meta issue #260
    private var sessionHadCamera = false
    /// Consecutive failed session rebuilds
    private var sessionFailures = 0
    /// Inputs have already left the initial `.inactive` state once
    private var inputsLeftInactive = false
    private var inputsRetries = 0
    /// Gestures not available for this app/glasses – stop trying
    private var inputsBlocked = false

    /// For photos only: according to Meta, `hvc1` also delivers with the iPhone locked (background) – `raw` only in the foreground.
    /// Medium resolution spares Bluetooth and battery; the photos themselves still arrive at 1440×1080.
    private let streamConfig = StreamConfiguration(videoCodec: .hvc1, resolution: .medium, frameRate: 15)
    /// As in Meta's BirdSpotter example: touchpad and both buttons. The capture button alone
    /// reported “active” there but delivered nothing. “Back” belongs to the app – otherwise it ends the session.
    private let inputsConfig = InputsConfiguration(sources: [.captouch, .captureButton, .actionButton], consumeBack: true)
    /// Meta: at least a 2 s pause between two sessions, otherwise the glasses can hang
    private let sessionGap: TimeInterval = 2
    private var lastTeardown: Date = .distantPast
    private let sessionStartTimeout: TimeInterval = 20
    private let hfpSettleDelay: TimeInterval = 2             // 2 s according to the Meta docs
    private let photoTimeout: UInt64 = 12_000_000_000         // 12 s
    /// How long the camera stays on after a photo (for quick follow-up questions), then it switches off
    private let cameraKeepAlive: UInt64 = 5_000_000_000       // 5 s – the light on the glasses goes out soon after the photo
    /// Wait at most this long for a running stream
    private let streamReadyTimeout: TimeInterval = 15
    /// Camera restart on the running session – then fall back: rebuild the session
    private let cameraRestartTimeout: TimeInterval = 8
    /// Let the exposure settle briefly after the camera starts
    private let exposureSettleDelay: UInt64 = 1_000_000_000    // 1 s – brightness and focus have settled
    /// A photo that is nearly black is retried this many times, after `blackRetryDelay`
    private let blackPhotoRetries = 2
    private let blackRetryDelay: UInt64 = 1_000_000_000        // 1 s
    /// Average brightness (0–255) below which an image counts as black
    private static let blackLuminanceThreshold = 6
    private static let luminanceProbeSize = 8
    private let pollInterval: UInt64 = 100_000_000             // 0.1 s
    /// Wait at most this long for the SDK to list the paired glasses
    private let deviceListTimeout: TimeInterval = 3
    /// Only attach inputs once the glasses are really connected (wait at most this long)
    private let deviceArrivalTimeout: TimeInterval = 10
    /// Pause before (re)attaching the inputs – value from Meta's BirdSpotter example
    private let inputsAttachDelay: UInt64 = 750_000_000        // 0.75 s
    private let maxInputsRetries = 5
    /// Rebuild an aborted session (tap and hold, temple closed) after this pause
    private let sessionRetryDelay: UInt64 = 5_000_000_000      // 5 s
    private let maxSessionRetries = 3
    /// If a session ran this long, earlier failed attempts no longer count
    private let stableSessionDuration: TimeInterval = 60

    private static let pausedMessage = tr("Paused – tap the glasses' touchpad to resume", "일시 정지됨 – 안경 터치패드를 한 번 탭하면 이어져요")

    private var wearables: any WearablesInterface { Wearables.shared }

    /// Session stays open after the photo (for gestures) – otherwise it ends with the camera
    private var keepsSession: Bool { gesturesEnabled && deviceSession != nil }

    /// Status without a running camera
    private var restingStatus: FrameSourceStatus { sessionPaused ? .error(Self.pausedMessage) : .standby }

    func configure(frameInterval: TimeInterval = 1.0, jpegQuality: CGFloat = 0.85) {
        gate.update(frameInterval: frameInterval, jpegQuality: jpegQuality)
    }

    // MARK: - Registration (one-time, via the Meta AI app)

    func startMonitoringRegistration() {
        guard WearablesSupport.isConfigured else {
            registrationLabel = tr("Meta SDK not available", "Meta SDK를 쓸 수 없어요")
            return
        }
        updateRegistration(wearables.registrationState)
        registrationTask?.cancel()
        registrationTask = Task { [weak self] in
            guard let stream = self?.wearables.registrationStateStream() else { return }
            for await state in stream {
                self?.updateRegistration(state)
            }
        }
    }

    private func updateRegistration(_ state: RegistrationState) {
        switch state {
        case .registered:
            isRegistered = true
            registrationLabel = tr("Registered", "등록됨")
        case .registering:
            isRegistered = false
            registrationLabel = tr("Registering …", "등록 중…")
        case .available:
            isRegistered = false
            registrationLabel = tr("Not registered", "등록 안 됨")
        case .unavailable:
            isRegistered = false
            registrationLabel = tr("Meta AI app missing", "Meta AI 앱이 없어요")
        @unknown default:
            isRegistered = false
            registrationLabel = tr("Unknown", "알 수 없음")
        }
    }

    func register() async {
        guard !isRegistered, WearablesSupport.isConfigured else { return }
        do {
            connectionStatus = .connecting
            try await wearables.startRegistration()
        } catch {
            connectionStatus = .error(tr("Registration failed: \(error.localizedDescription)", "등록에 실패했어요: \(error.localizedDescription)"))
        }
    }

    func unregister() async {
        stop()
        do {
            try await wearables.startUnregistration()
        } catch {
            connectionStatus = .error(tr("Unregistering failed: \(error.localizedDescription)", "등록 해제에 실패했어요: \(error.localizedDescription)"))
        }
    }

    // MARK: - FrameSource

    /// Select the glasses as the image source: checks registration and camera permission and opens (with gestures)
    /// the session – but doesn't film yet.
    func start() throws {
        isArmed = true
        isSuspended = false
        guard startTask == nil, sessionTask == nil, deviceSession == nil else { return } // already running / starting
        Task { [weak self] in
            guard let self, await self.ensureAccess(), self.isArmed, self.deviceSession == nil else { return }
            self.connectionStatus = .standby
            // The SDK's list of glasses is there before the first picture is wanted; opens nothing
            _ = await self.pairedDeviceIdentifier()
            self.ensureGestureSession(resetRetries: true)
        }
    }

    func stop() {
        isArmed = false
        cancelPendingWork()
        teardown(status: .disconnected)
    }

    /// Only a fresh frame from a currently running capture – never an old one
    func consumeFrame() -> Data? {
        isRunning ? latestFrame : nil
    }

    /// Start the camera early (e.g. while the user is still saying “What does it say on …”)
    func prepareCapture() {
        guard isArmed else { return }
        scheduleIdleStop()
        // Already running, starting (stream not yet “streaming”) or session being set up
        guard camera == nil, startTask == nil else { return }
        startTask = Task { [weak self] in
            await self?.startStreaming()
            self?.startTask = nil
        }
    }

    /// Trigger a photo directly on the glasses (sharper than a video frame). Starts the camera on
    /// demand and switches it off again after a short grace period.
    func capturePhoto() async -> Data? {
        guard isArmed else { return nil }
        if !isRunning {
            guard await bringUpCamera() else {
                scheduleIdleStop()
                return nil
            }
            try? await Task.sleep(nanoseconds: exposureSettleDelay)
        }
        idleStopTask?.cancel()
        var photo = await takePhoto()
        var attempt = 0
        while let data = photo, Self.isNearlyBlack(data), attempt < blackPhotoRetries {
            attempt += 1
            print("[Glasses] Photo is black (\(data.count) bytes) – retry \(attempt)/\(blackPhotoRetries)")
            try? await Task.sleep(nanoseconds: blackRetryDelay)
            photo = await takePhoto()
        }
        scheduleIdleStop()
        return photo
    }

    /// Exactly this many photos out of the stream, none thrown away: `capturePhoto()` takes two and keeps the better one,
    /// which sounds like two pictures (user, 2026-12-31)
    /// - Returns: empty when the glasses deliver none
    func captureStills(_ count: Int, pause: UInt64, onShot: (Int) -> Void) async -> [Data] {
        guard isArmed else { return [] }
        if !isRunning {
            guard await bringUpCamera() else {
                scheduleIdleStop()
                return []
            }
            try? await Task.sleep(nanoseconds: exposureSettleDelay)
        }
        idleStopTask?.cancel()
        defer { scheduleIdleStop() }
        var shots: [Data] = []
        for number in 0..<count {
            if number > 0 { try? await Task.sleep(nanoseconds: pause) }
            guard isRunning else { break }
            onShot(number)
            guard let shot = await takeStill(timeout: number == 0 ? photoTimeout : secondShotTimeout) else { break }
            if !Self.isNearlyBlack(shot) { shots.append(shot) }
        }
        if !shots.isEmpty { lastCaptureWasFrame = false }
        return shots
    }

    // MARK: - Sharp pictures (small print)

    /// Pictures in the camera's full resolution, for the print of a book. A photo out of the video stream has only
    /// 1440×1080 dots for the whole room. Meta's standalone photo is experimental: the stream wakes the camera, the photo
    /// function starts, then the stream has to stop, because both want the camera (as in Meta's BirdSpotter example).
    /// Waking the camera and changing to the photo function takes several seconds: `prepareForPhotos` does it beforehand.
    /// - Parameters:
    ///   - compressed: as small a file as possible
    ///   - patience: seconds until a picture has to be here
    ///   - onShot: called with its number at the moment a picture is taken, before it has arrived
    /// - Returns: empty when the glasses do not deliver such a picture in time – then `capturePhoto()` is the way
    func captureSharpPhotos(_ count: Int, pause: UInt64, compressed: Bool, patience: TimeInterval, onShot: (Int) -> Void) async -> [Data] {
        transferShare = nil
        defer { transferShare = nil }
        guard isArmed else { return [] }
        sharpArrivedLate = false
        await preparing?.value
        // Tried a moment ago while preparing: not again, the user is holding the book still
        guard !sharpRefused else {
            sharpRefused = false
            return []
        }
        let cam: Camera
        if let ready = sharpCamera {
            cam = ready
        } else {
            guard !takingSharp, let armed = await armSharp() else { return [] }
            cam = armed
        }
        idleStopTask?.cancel()
        defer { disarmSharp(cam) }
        var shots: [Data] = []
        while shots.count < count {
            if !shots.isEmpty { try? await Task.sleep(nanoseconds: pause) }
            sharpPhoto = nil
            sharpFailed = false
            guard camera === cam else { break }
            lastProgress = nil
            transferShare = nil
            let taken = Date()
            // Compressed more: the print stays as legible (measured on the user's own picture: 84 % of the letters at 2.2 MB,
            // 85 % at 0.6 MB, 46 % at the size of a stream photo) and it arrives several times sooner
            cam.photo.capturePhoto(resolution: .full, quality: compressed ? .low : .medium)
            onShot(shots.count)
            let arrived = await waitForTransfer(cam, since: taken, patience: patience)
            sharpSeconds = Date().timeIntervalSince(taken)
            guard arrived, let shot = sharpPhoto, !Self.isNearlyBlack(shot) else {
                sharpArrivedLate = lastProgress != nil && !arrived
                break
            }
            shots.append(shot)
        }
        sharpPhoto = nil
        return shots
    }

    /// The next picture can be taken at once
    var isReadyToShoot: Bool { sharpCamera != nil || (isRunning && !takingSharp) }

    /// Pictures are due in a few seconds: wakes the camera now, so that nobody has to wait for it then. May be called
    /// again and again. Not used after all: the camera is released by itself.
    /// - Parameter sharp: false = these glasses have refused full resolution before
    func prepareForPhotos(sharp: Bool) {
        guard isArmed, preparing == nil, !takingSharp, !isReadyToShoot,
              Date().timeIntervalSince(lastPreparation) >= preparationGap else { return }
        lastPreparation = Date()
        sharpRefused = false
        let id = UUID()
        preparation = id
        preparing = Task { [weak self] in
            guard let self else { return }
            if sharp {
                let armed = await self.armSharp()
                // Released meanwhile (call, another app, end of the reading): do not open it again
                if armed == nil, self.sharpWasTried, self.preparation == id {
                    self.sharpRefused = true
                    _ = await self.bringUpCamera()
                }
            } else {
                _ = await self.bringUpCamera()
            }
            guard self.preparation == id else { return }
            self.preparing = nil
            self.scheduleIdleStop(after: self.preparedKeepAlive)
        }
    }

    /// Pictures are due now: waits until the camera is ready, or has turned out not to come
    func finishPreparing(sharp: Bool) async {
        if !isReadyToShoot, preparing == nil {
            lastPreparation = .distantPast
            prepareForPhotos(sharp: sharp)
        }
        await preparing?.value
    }

    /// Camera on, photo function started, stream stopped
    private func armSharp() async -> Camera? {
        sharpWasTried = false
        let begun = Date()
        wakingSeconds = nil
        if !isRunning {
            guard await bringUpCamera() else {
                scheduleIdleStop()
                return nil
            }
        }
        let streaming = Date()
        idleStopTask?.cancel()
        guard let cam = camera else { return nil }
        sharpWasTried = true
        takingSharp = true
        sharpState = .stopped
        cam.photo.statePublisher.listen { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.sharpState = state
            }
        }.store(in: streamTokens)
        cam.photo.photoDataPublisher.listen { [weak self] capture in
            let data = capture.imageData
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.sharpPhoto = data
            }
        }.store(in: streamTokens)
        cam.photo.transferProgressPublisher.listen { [weak self] progress in
            let share = progress.totalBytes > 0 ? progress.fraction : nil
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.lastProgress = Date()
                self.transferShare = share
            }
        }.store(in: streamTokens)
        cam.photo.errorPublisher.listen { [weak self] error in
            print("[Glasses] Sharp photo failed: \(error)")
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.sharpFailed = true
            }
        }.store(in: streamTokens)
        sharpFailed = false
        cam.photo.start()
        guard await waitForSharp(cam, timeout: sharpStartTimeout, until: { self.sharpState == .started }) else {
            disarmSharp(cam)
            return nil
        }
        // Brightness settles while the photo function starts, not one after the other
        let settling = exposureSettle - Date().timeIntervalSince(streaming)
        if settling > 0 { try? await Task.sleep(nanoseconds: UInt64(settling * 1_000_000_000)) }
        cam.stream.stop()
        guard await waitForSharp(cam, timeout: sharpStartTimeout, until: { cam.stream.state == .stopped }), camera === cam else {
            disarmSharp(cam)
            return nil
        }
        sharpCamera = cam
        wakingSeconds = (streaming.timeIntervalSince(begun), Date().timeIntervalSince(streaming))
        return cam
    }

    /// The stream is down: the next photo starts the camera anew. Nothing to do if it was released meanwhile
    private func disarmSharp(_ cam: Camera) {
        guard camera === cam else { return }
        cam.photo.stop()
        if keepsSession { stopCamera(status: restingStatus) } else { teardown(status: .standby) }
    }

    /// Ready for a picture in full resolution; ends with the camera (`stopCamera`)
    private var sharpCamera: Camera?
    private var preparing: Task<Void, Never>?
    private var preparation: UUID?
    private var lastPreparation = Date.distantPast
    /// Until the camera ran, and from then until its photo function was ready: shows where the wait before a picture comes from
    private(set) var wakingSeconds: (camera: TimeInterval, sharp: TimeInterval)?
    /// The same in single steps, for the conversation: one look tells which of them is the slow one
    private(set) var wakingSteps: [(name: String, seconds: TimeInterval)] = []
    private var streamBegun: Date?
    private let exposureSettle: TimeInterval = 1
    /// The camera ran, but its photo function did not start
    private var sharpWasTried = false
    private var sharpRefused = false
    /// Glasses that cannot be reached are not asked every second
    private let preparationGap: TimeInterval = 20
    private let preparedKeepAlive: UInt64 = 45_000_000_000
    private var takingSharp = false
    private var sharpState = PhotoState.stopped
    private var sharpPhoto: Data?
    private var sharpFailed = false
    private let sharpStartTimeout: TimeInterval = 6
    /// Parts have come, then none for this long: the rest will not come
    private let sharpStallTimeout: TimeInterval = 8
    /// How long the last sharp picture took to arrive
    private(set) var sharpSeconds: TimeInterval = 0
    private var lastProgress: Date?
    /// How much of the sharp picture is here, from 0 to 1; nil while nothing is under way
    private(set) var transferShare: Double?
    /// The last picture was on its way but too slow
    private(set) var sharpArrivedLate = false

    private func waitForTransfer(_ cam: Camera, since taken: Date, patience: TimeInterval) async -> Bool {
        while sharpPhoto == nil {
            guard camera === cam, !sharpFailed else { return false }
            let now = Date()
            let latest = taken.addingTimeInterval(patience)
            let limit = lastProgress.map { min($0.addingTimeInterval(sharpStallTimeout), latest) } ?? latest
            guard now < limit else { return false }
            try? await Task.sleep(nanoseconds: pollInterval)
        }
        return true
    }

    private func waitForSharp(_ cam: Camera, timeout: TimeInterval, until done: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if done() { return true }
            guard camera === cam, !sharpFailed else { return false }
            try? await Task.sleep(nanoseconds: pollInterval)
        }
        return done()
    }

    /// True if the JPEG is (almost) completely black. Undecodable data counts as not black.
    private static func isNearlyBlack(_ data: Data) -> Bool {
        guard let cgImage = UIImage(data: data)?.cgImage else { return false }
        let side = luminanceProbeSize
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }
        let average = pixels.reduce(0) { $0 + Int($1) } / pixels.count
        return average < blackLuminanceThreshold
    }

    /// Start the camera and wait for the stream. If it doesn't restart on the continuing session
    /// (Meta issue #260), the whole session is rebuilt once (with at least a 2 s pause).
    private func bringUpCamera() async -> Bool {
        let reused = sessionHadCamera && deviceSession != nil
        prepareCapture()
        idleStopTask?.cancel() // don't switch off during startup
        if await waitForStreaming(timeout: reused ? cameraRestartTimeout : streamReadyTimeout) { return true }
        guard reused, isArmed, !isRunning, !sessionPaused else { return false }
        print("[Glasses] Camera does not restart on the running session – rebuilding session")
        startTask?.cancel()
        startTask = nil
        teardown(status: .connecting)
        prepareCapture()
        idleStopTask?.cancel()
        return await waitForStreaming(timeout: streamReadyTimeout)
    }

    private func waitForStreaming(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if isRunning { return true }
            // Startup is done, but without a camera or with an error → stop waiting
            if startTask == nil {
                if camera == nil { return false }
                if case .error = connectionStatus { return false }
            }
            try? await Task.sleep(nanoseconds: pollInterval)
        }
        return isRunning
    }

    /// After the grace period without another photo: release the camera (and the session too, without gestures)
    private func scheduleIdleStop(after seconds: UInt64? = nil) {
        idleStopTask?.cancel()
        let wait = seconds ?? cameraKeepAlive
        idleStopTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: wait)
            guard !Task.isCancelled, let self, self.isArmed else { return }
            self.startTask?.cancel()
            self.startTask = nil
            if self.keepsSession {
                self.stopCamera(status: self.restingStatus)
            } else {
                self.teardown(status: .standby)
            }
        }
    }

    /// The last capture was only a video frame (the glasses delivered no photo) – too coarse for small text
    private(set) var lastCaptureWasFrame = false
    /// A second shot must not hold up the answer for long
    private let secondShotTimeout: UInt64 = 4_000_000_000
    private var photoGeneration = 0
    private var latestFrameAt = Date.distantPast
    private let freshFrame: TimeInterval = 3
    private static let sharpnessProbeSize = 384

    /// Two shots, the sharper one wins (a moving head blurs one of them easily). No photo at all → one more
    /// try, and only then the video frame as the fallback.
    private func takePhoto() async -> Data? {
        var still = await takeStill(timeout: photoTimeout)
        if let first = still {
            if let second = await takeStill(timeout: secondShotTimeout), Self.sharpness(second) > Self.sharpness(first) {
                still = second
            }
        } else {
            still = await takeStill(timeout: secondShotTimeout)
        }
        lastCaptureWasFrame = still == nil
        // Only a frame of this moment stands in for the photo
        return still ?? (Date().timeIntervalSince(latestFrameAt) < freshFrame ? latestFrame : nil)
    }

    /// One photo from the glasses; nil if the camera is not streaming or nothing arrives in time
    private func takeStill(timeout: UInt64) async -> Data? {
        guard let stream = camera?.stream, stream.state == .streaming else { return nil }
        photoWaiter?.resume(returning: nil)
        photoWaiter = nil
        photoGeneration += 1
        let generation = photoGeneration
        return await withCheckedContinuation { continuation in
            photoWaiter = continuation
            if !stream.capturePhoto(format: .jpeg) {
                resolvePhoto(nil)
                return
            }
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: timeout)
                // Only this shot's own timer may give up – not the timer of an earlier shot
                guard let self, self.photoGeneration == generation else { return }
                self.resolvePhoto(nil)
            }
        }
    }

    /// Mean squared brightness step between neighbouring pixels – higher means sharper
    private static func sharpness(_ data: Data) -> Double {
        guard let cgImage = UIImage(data: data)?.cgImage else { return 0 }
        let side = sharpnessProbeSize
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .low
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return 0 }
        var total = 0.0
        for y in 0..<(side - 1) {
            for x in 0..<(side - 1) {
                let here = Double(pixels[y * side + x])
                let right = Double(pixels[y * side + x + 1]) - here
                let below = Double(pixels[(y + 1) * side + x]) - here
                total += right * right + below * below
            }
        }
        return total / Double((side - 1) * (side - 1))
    }

    private func resolvePhoto(_ data: Data?) {
        photoWaiter?.resume(returning: data)
        photoWaiter = nil
    }

    // MARK: - Flow

    /// SDK ready, glasses registered, camera permission granted? (Granting may open the Meta AI app once)
    private func ensureAccess() async -> Bool {
        guard WearablesSupport.isConfigured else {
            connectionStatus = .error(tr("Meta SDK not available – restart the app", "Meta SDK를 쓸 수 없어요 – 앱을 다시 시작해 주세요"))
            return false
        }
        guard wearables.registrationState == .registered else {
            connectionStatus = .error(tr("Connect the glasses first: Settings → “Connect glasses via Meta AI”", "먼저 안경을 연결하세요: 설정 → “Meta AI로 안경 연결”"))
            await register()
            return false
        }
        // Asked once after the app was started, when the glasses are chosen; not again while somebody waits for a picture
        guard !accessGranted else { return true }
        do {
            if try await wearables.checkPermissionStatus(.camera) != .granted {
                guard try await wearables.requestPermission(.camera) == .granted else {
                    connectionStatus = .error(tr("Camera permission denied – allow it in the Meta AI app", "카메라 권한이 거부됐어요 – Meta AI 앱에서 허용해 주세요"))
                    return false
                }
            }
        } catch {
            connectionStatus = .error(tr("Camera permission not possible: \(error.localizedDescription)", "카메라 권한을 받을 수 없어요: \(error.localizedDescription)"))
            return false
        }
        accessGranted = true
        return true
    }
    /// Forgotten when a camera fails: the permission may have been taken away in the Meta AI app
    private var accessGranted = false

    /// Get the started session – builds it if needed. Concurrent callers (photo and gestures)
    /// wait for the same setup so that two sessions never arise.
    private func startedSession() async -> DeviceSession? {
        if let session = deviceSession, sessionTask == nil {
            switch session.state {
            case .started:
                return session
            case .paused:
                connectionStatus = .error(Self.pausedMessage)
                return nil
            default:
                // Stuck or already ended → tear down cleanly and rebuild
                teardown(status: .connecting)
            }
        }
        if let pending = sessionTask { return await pending.value }
        sessionAttempt += 1
        let attempt = sessionAttempt
        let task = Task { [weak self] () -> DeviceSession? in
            let session = await self?.openSession()
            if self?.sessionAttempt == attempt { self?.sessionTask = nil }
            return session
        }
        sessionTask = task
        return await task.value
    }

    /// The paired glasses to run the session on: a connected one first, then a compatible one.
    /// The list can arrive a moment after start-up, so wait briefly for it.
    private func pairedDeviceIdentifier() async -> DeviceIdentifier? {
        let deadline = Date().addingTimeInterval(deviceListTimeout)
        var devices: [Device] = []
        repeat {
            devices = Wearables.shared.devices.compactMap { Wearables.shared.deviceForIdentifier($0) }
            if !devices.isEmpty { break }
            try? await Task.sleep(nanoseconds: pollInterval)
        } while Date() < deadline && !Task.isCancelled
        let rank: (Device) -> Int = { device in
            if device.linkState == .connected { return 0 }
            return device.compatibility() == .compatible ? 1 : 2
        }
        return devices.min { rank($0) < rank($1) }?.identifier
    }

    /// Create and start the session and (with gestures) attach the inputs
    private func openSession() async -> DeviceSession? {
        connectionStatus = .connecting

        // 1. Registration and camera permission
        guard await ensureAccess(), !Task.isCancelled else { return nil }
        let sinceLast = Date().timeIntervalSince(lastTeardown)
        if sinceLast < sessionGap {
            try? await Task.sleep(nanoseconds: UInt64((sessionGap - sinceLast) * 1_000_000_000))
        }
        guard !Task.isCancelled, isArmed else { return nil }

        // 2. Device session
        let session: DeviceSession
        do {
            // Named device, not AutoDeviceSelector: that one fills in asynchronously and is still
            // empty right after the tap, which fails with noEligibleDevice (see Meta's BirdSpotter sample)
            guard let identifier = await pairedDeviceIdentifier() else {
                connectionStatus = .error(tr("No paired glasses found. Connect them in the Meta AI app, then \"Connect glasses via Meta AI\".", "연결된 안경을 찾지 못했어요. Meta AI 앱에서 연결한 뒤 “Meta AI로 안경 연결”을 눌러 주세요."))
                return nil
            }
            session = try wearables.createSession(deviceSelector: SpecificDeviceSelector(device: identifier))
        } catch {
            connectionStatus = .error(describe(error))
            return nil
        }
        deviceSession = session
        // Subscribe before start() – publishers don't replay anything
        session.statePublisher.listen { [weak self] state in
            Task { @MainActor [weak self] in self?.handle(sessionState: state, of: session) }
        }.store(in: sessionTokens)
        do {
            try session.start()
        } catch {
            teardown(status: .error(describe(error)))
            await handleUpdateRequirement(error)
            return nil
        }
        guard await waitUntilStarted(session), deviceSession === session else {
            if deviceSession === session {
                teardown(status: .error(tr("Glasses not responding. Switched on, temples open, within Bluetooth range?", "안경이 응답하지 않아요. 전원, 안경다리 펼침, 블루투스 거리를 확인하세요.")))
            }
            return nil
        }
        sessionStartedAt = Date()
        observeDevice(session.device)

        // 3. Gestures – independent of the photo, which may already be waiting
        if gesturesEnabled { scheduleInputsAttach(to: session, waitForDevice: true) }
        return session
    }

    private func waitUntilStarted(_ session: DeviceSession) async -> Bool {
        let deadline = Date().addingTimeInterval(sessionStartTimeout)
        while Date() < deadline, !Task.isCancelled {
            switch session.state {
            case .started, .paused: return true
            case .stopping, .stopped: return false
            case .idle, .starting: try? await Task.sleep(nanoseconds: pollInterval)
            }
        }
        return false
    }

    private func startStreaming() async {
        connectionStatus = .connecting
        wakingSteps = []
        var step = Date()
        func passed(_ name: String) {
            wakingSteps.append((name, Date().timeIntervalSince(step)))
            step = Date()
        }

        // Audio over the glasses (HFP) has to be set up and settled BEFORE the stream starts. Begun here, it settles while the session
        // is opened: one after the other it cost two seconds more the first time after every start of the app (user, 2026-12-31)
        try? AudioSessionManager.shared.configureForVoiceChat()
        let soundBegun = Date()

        // 1.–2. Registration, permission and session (usually already running for gestures)
        guard let session = await startedSession(), !Task.isCancelled, camera == nil else { return }
        passed(tr("connection", "안경 연결"))

        // 3. Camera + stream – a stopped camera is invalid, so add it anew for every photo
        let cam: Camera
        do {
            guard let created = try session.addCamera(config: streamConfig) else {
                failCamera(tr("Glasses camera not available", "안경 카메라를 쓸 수 없어요"))
                return
            }
            cam = created
        } catch {
            failCamera(describe(error))
            return
        }
        camera = cam
        sessionHadCamera = true
        subscribe(to: cam)

        // 4. What is left of the time the audio needs the first time
        if !audioSettled {
            let left = hfpSettleDelay - Date().timeIntervalSince(soundBegun)
            if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
            audioSettled = true
        }
        guard !Task.isCancelled, camera === cam else { return }
        passed(tr("sound", "소리"))
        cam.stream.start()
        streamBegun = Date()
    }

    private func subscribe(to cam: Camera) {
        let stream = cam.stream
        // Ignore old callbacks from an already stopped camera – the camera comes and goes
        stream.statePublisher.listen { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.handle(state: state)
            }
        }.store(in: streamTokens)

        stream.videoFramePublisher.listen { [weak self, gate] frame in
            // Conversion off the main thread, only the result goes to the UI
            guard let image = frame.makeUIImage() else { return }
            let jpeg = gate.jpegIfDue(image)
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.latestImage = image
                self.frameCount += 1
                if let jpeg { (self.latestFrame, self.latestFrameAt) = (jpeg, Date()) }
            }
        }.store(in: streamTokens)

        stream.photoDataPublisher.listen { [weak self] photo in
            let data = photo.data
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.resolvePhoto(data)
            }
        }.store(in: streamTokens)

        stream.errorPublisher.listen { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self, self.camera === cam else { return }
                self.handle(error: error)
            }
        }.store(in: streamTokens)
    }

    private func handle(state: StreamState) {
        // Stopped by the app itself, to make room for a sharp picture
        if takingSharp, state == .stopping || state == .stopped {
            isRunning = false
            return
        }
        switch state {
        case .streaming:
            if let begun = streamBegun { wakingSteps.append((tr("picture", "영상"), Date().timeIntervalSince(begun))) }
            streamBegun = nil
            isRunning = true
            connectionStatus = .connected
        case .paused:
            // Tapped the touchpad once → stream paused; don't restart. Not running: the last frame would pass for what is in view now
            isRunning = false
            connectionStatus = .error(Self.pausedMessage)
        case .waitingForDevice, .starting, .stopping:
            connectionStatus = .connecting
        case .stopped:
            isRunning = false
            if isArmed {
                // Ended externally (e.g. temple closed) → tear down the camera, the next photo restarts it
                let status = connectionStatus.isReady || connectionStatus == .connecting ? restingStatus : connectionStatus
                if keepsSession { stopCamera(status: status) } else { teardown(status: status) }
            } else if connectionStatus == .connecting || connectionStatus == .connected {
                connectionStatus = .disconnected
            }
        @unknown default:
            break
        }
    }

    private func handle(error: StreamError) {
        if error == .photoCaptureFailed {
            resolvePhoto(nil)
            return // Stream keeps running
        }
        let message = describe(error)
        print("[Glasses] Error: \(message)")
        failCamera(message)
    }

    /// Camera failed: tear down only it (session stays for gestures) – without gestures, everything
    private func failCamera(_ message: String) {
        accessGranted = false
        if keepsSession {
            stopCamera(status: .error(message))
        } else {
            teardown(status: .error(message))
        }
    }

    /// Release camera and session immediately (e.g. before iOS suspends the app), but stay ready.
    /// Back in the foreground, `restoreGestureSession()` brings the gestures back.
    func releaseCamera() {
        isSuspended = true
        cancelPendingWork()
        guard deviceSession != nil else { return }
        teardown(status: isArmed ? .standby : .disconnected)
    }

    /// Rebuild the gesture session (e.g. when the app comes to the foreground)
    func restoreGestureSession() {
        isSuspended = false
        ensureGestureSession(resetRetries: true)
    }

    private func cancelPendingWork() {
        // Not cancelled: its waiting would turn into a busy loop. It sees that it is no longer wanted
        preparation = nil
        preparing = nil
        lastPreparation = .distantPast
        idleStopTask?.cancel()
        idleStopTask = nil
        startTask?.cancel()
        startTask = nil
        sessionRetryTask?.cancel()
        sessionRetryTask = nil
        sessionTask?.cancel()
        sessionTask = nil
        sessionAttempt += 1
    }

    /// Release only the camera – the session (and with it the gestures) stays open
    private func stopCamera(status: FrameSourceStatus) {
        resolvePhoto(nil)
        streamTokens.clear()
        camera?.stop()
        camera = nil
        sharpCamera = nil
        takingSharp = false
        isRunning = false
        latestFrame = nil
        latestImage = nil
        connectionStatus = status
    }

    /// Tear everything down, top to bottom: inputs → camera → session
    private func teardown(status: FrameSourceStatus) {
        if deviceSession != nil { lastTeardown = Date() }
        inputsAttachTask?.cancel()
        inputsAttachTask = nil
        detachInputs(from: deviceSession)
        inputsRetries = 0
        inputsBlocked = false
        stopCamera(status: status)
        sessionTokens.clear()
        deviceSession?.stop()
        deviceSession = nil
        sessionHadCamera = false
        sessionPaused = false
    }

    // MARK: - Persistent session for gestures

    /// Set up the session for gestures if none is running (idempotent)
    private func ensureGestureSession(resetRetries: Bool = false) {
        if resetRetries { sessionFailures = 0 }
        guard isArmed, !isSuspended, gesturesEnabled, deviceSession == nil, sessionTask == nil, startTask == nil else { return }
        Task { [weak self] in
            guard let self else { return }
            guard await self.startedSession() != nil else {
                self.scheduleSessionRetry()
                return
            }
            if self.camera == nil, self.startTask == nil { self.connectionStatus = self.restingStatus }
        }
    }

    /// Rebuild an aborted or failed session after a pause – limited so the
    /// app doesn't wrestle endlessly with another app (e.g. Meta AI) over the glasses
    private func scheduleSessionRetry() {
        // Temples closed: don't try – when they open, `apply` rebuilds the session
        guard isArmed, !isSuspended, gesturesEnabled, hingesOpen != false, sessionFailures < maxSessionRetries else { return }
        // Already scheduled (e.g. a startup error reports via the status and the return value) → count only once
        guard sessionRetryTask == nil else { return }
        sessionFailures += 1
        sessionRetryTask = Task { [weak self, sessionRetryDelay] in
            try? await Task.sleep(nanoseconds: sessionRetryDelay)
            guard !Task.isCancelled, let self else { return }
            self.sessionRetryTask = nil
            self.ensureGestureSession()
        }
    }

    private func handle(sessionState state: DeviceSessionState, of session: DeviceSession) {
        guard deviceSession === session else { return } // old session
        switch state {
        case .paused:
            sessionPaused = true
            connectionStatus = .error(Self.pausedMessage)
        case .started:
            guard sessionPaused else { return }
            sessionPaused = false
            connectionStatus = isRunning ? .connected : .standby
            if gesturesEnabled, inputs == nil { scheduleInputsAttach(to: session, waitForDevice: true) }
        case .stopped:
            // Ended externally: tap and hold on the touchpad, temples closed, glasses off
            sessionEnded()
        case .idle, .starting, .stopping:
            break
        }
    }

    private func sessionEnded() {
        if Date().timeIntervalSince(sessionStartedAt) > stableSessionDuration { sessionFailures = 0 }
        idleStopTask?.cancel()
        idleStopTask = nil
        startTask?.cancel()
        startTask = nil
        let status: FrameSourceStatus = isArmed
            ? (connectionStatus.isReady || connectionStatus == .connecting ? .standby : connectionStatus)
            : .disconnected
        teardown(status: status)
        scheduleSessionRetry()
    }

    private func gesturesEnabledChanged() {
        if gesturesEnabled {
            ensureGestureSession(resetRetries: true)
            if let session = deviceSession, inputs == nil { scheduleInputsAttach(to: session, waitForDevice: false) }
            return
        }
        inputsAttachTask?.cancel()
        inputsAttachTask = nil
        sessionRetryTask?.cancel()
        sessionRetryTask = nil
        detachInputs(from: deviceSession)
        gestureHint = nil
        // Without gestures as before: session only while the camera runs
        if camera == nil, startTask == nil, deviceSession != nil {
            teardown(status: isArmed ? .standby : .disconnected)
        }
    }

    // MARK: - Gestures (MWDATInputs, experimental)

    /// Attach inputs (again) – after a short pause, when the glasses are really there and no photo
    /// is being transferred. Attached too early, they fail silently once (`deviceDisconnected`).
    private func scheduleInputsAttach(to session: DeviceSession, waitForDevice: Bool) {
        guard gesturesEnabled, !inputsBlocked, inputsAttachTask == nil else { return }
        inputsAttachTask = Task { [weak self, inputsAttachDelay, pollInterval, deviceArrivalTimeout] in
            try? await Task.sleep(nanoseconds: inputsAttachDelay)
            if waitForDevice {
                let deadline = Date().addingTimeInterval(deviceArrivalTimeout)
                while session.device?.linkState != .connected, Date() < deadline, !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: pollInterval)
                }
            }
            // Don't touch anything while a photo is coming over Bluetooth – otherwise it drops out again
            while self?.photoWaiter != nil, !Task.isCancelled {
                try? await Task.sleep(nanoseconds: pollInterval)
            }
            guard !Task.isCancelled, let self else { return }
            self.inputsAttachTask = nil
            guard self.isArmed, self.gesturesEnabled, self.deviceSession === session, session.state == .started else { return }
            self.detachInputs(from: session)
            self.attachInputs(to: session)
        }
    }

    private func attachInputs(to session: DeviceSession) {
        guard inputs == nil else { return }
        let attached: Inputs?
        do {
            attached = try session.addInputs(configuration: inputsConfig)
        } catch {
            print("[Glasses] Gestures not attached: \(error.localizedDescription)")
            retryInputs(on: session)
            return
        }
        guard let attached else {
            // Session is running, but the glasses offer no gestures – a fact, not an error
            gestureHint = tr("These glasses report no gestures", "이 안경은 제스처를 지원하지 않아요")
            return
        }
        inputs = attached
        inputsLeftInactive = false
        // Subscribe right away – these publishers don't replay anything either
        attached.statePublisher.listen { [weak self] state in
            Task { @MainActor [weak self] in self?.handle(inputsState: state, of: attached) }
        }.store(in: inputsTokens)
        attached.errorPublisher.listen { [weak self] error in
            Task { @MainActor [weak self] in self?.handle(inputsError: error, of: attached) }
        }.store(in: inputsTokens)
        let events = attached.events
        inputsDrain = Task { [weak self] in
            for await event in events {
                self?.handle(inputEvent: event)
            }
            // Stream ended (e.g. after an error) – the capability stays attached, so reattach
            guard !Task.isCancelled, let self, self.inputs === attached, let session = self.deviceSession else { return }
            self.retryInputs(on: session)
        }
    }

    /// Reattach inputs, at most `maxInputsRetries` times in a row (reset as soon as they are active)
    private func retryInputs(on session: DeviceSession) {
        guard !inputsBlocked, inputsAttachTask == nil else { return }
        guard inputsRetries < maxInputsRetries else {
            gestureHint = tr("Glasses gestures are not responding – switch the glasses off and on", "안경 제스처가 응답하지 않아요 – 안경을 껐다 켜 주세요")
            return
        }
        inputsRetries += 1
        scheduleInputsAttach(to: session, waitForDevice: false)
    }

    private func detachInputs(from session: DeviceSession?) {
        inputsDrain?.cancel()
        inputsDrain = nil
        inputsTokens.clear()
        if inputs != nil { try? session?.removeInputs() }
        inputs = nil
        inputsLeftInactive = false
        gesturesActive = false
    }

    private func handle(inputsState state: InputsState, of capability: Inputs) {
        guard inputs === capability, let session = deviceSession else { return }
        switch state {
        case .active:
            inputsLeftInactive = true
            inputsRetries = 0
            gesturesActive = true
            gestureHint = nil
        case .activating, .deactivating:
            inputsLeftInactive = true
        case .inactive:
            gesturesActive = false
            // “inactive” is also the initial state – only a relapse counts (e.g. after a photo
            // or an activation that timed out after 10 s)
            guard inputsLeftInactive else { return }
            retryInputs(on: session)
        @unknown default:
            break
        }
    }

    private func handle(inputsError error: InputsError, of capability: Inputs) {
        guard inputs === capability else { return }
        print("[Glasses] Gesture error: \(error.description)")
        switch error {
        case .permissionDenied:
            inputsBlocked = true
            gesturesActive = false
            gestureHint = tr("Gestures not enabled – is developer mode on in the Meta AI app?", "제스처가 허용되지 않았어요 – Meta AI 앱에서 개발자 모드가 켜져 있나요?")
        case .capabilityUnavailable:
            inputsBlocked = true
            gesturesActive = false
            gestureHint = tr("These glasses offer no gestures to apps", "이 안경은 앱에 제스처를 제공하지 않아요")
        default:
            // Reattaching handles everything else (errors leave the capability attached)
            if let session = deviceSession { retryInputs(on: session) }
        }
    }

    /// Count rapid taps: four within `quadTapWindow` fire `.quadTap`; a lone double-tap falls back to `.listen`.
    private func registerTap(_ taps: Int) {
        tapCount += taps
        tapResetTask?.cancel()
        if tapCount >= 4 {
            tapCount = 0
            onGesture?(.quadTap)
            return
        }
        let pending = tapCount
        tapResetTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((self?.quadTapWindow ?? 1.2) * 1_000_000_000))
            guard let self, !Task.isCancelled, self.tapCount == pending else { return }
            self.tapCount = 0
            // No further taps came – treat it as the normal "listen" double tap
            self.onGesture?(.listen)
        }
    }

    /// Translate a glasses gesture into the app's language. Everything is logged – how the real
    /// glasses split double press and swipe has not yet been measured on hardware.
    /// Taps counted inside the quad-tap window
    private var tapCount = 0
    /// Four taps arrive as two of these events; counted as one each, eight taps were needed
    private let tapsPerSelect = 2
    private var tapResetTask: Task<Void, Never>?
    /// Four taps must arrive within this time to count as a quad tap
    private let quadTapWindow: TimeInterval = 1.2

    private func handle(inputEvent event: InputEvent) {
        print("[Glasses] Gesture: \(event)")
        switch event {
        case .select:
            // Double tap on the touchpad. Four quick taps = power-save toggle; a single double-tap = listen.
            registerTap(tapsPerSelect)
        case .capture(let pressType, _, _):
            // Short press only – hold and double press stay unused
            guard pressType == .shortPress else { return }
            onGesture?(.photo)
        case .button:
            // Action button (Oakley Meta Vanguard) like double tap
            registerTap(1)
        case .back:
            onGesture?(.cancel)
        case .nav, .drag:
            // Swipe (otherwise the glasses' volume) – deliberately no action
            break
        @unknown default:
            break
        }
    }

    // MARK: - Device state (name, battery, temples)

    private func observeDevice(_ device: Device?) {
        deviceTokens.clear()
        guard let device else { return }
        hasActiveDevice = true
        glassesName = device.name.isEmpty ? device.nameOrId() : device.name
        if !device.name.isEmpty { AudioSessionManager.shared.glassesNameHint = device.name }
        deviceModel = Self.modelName(device.deviceType())
        apply(DeviceState(linkState: device.linkState, batteryLevel: device.batteryLevel, hingeState: device.hingeState))
        switch device.compatibility() {
        case .deviceUpdateRequired: updateHint = tr("Glasses update required: open the Meta AI app and update the firmware.", "안경 업데이트가 필요해요: Meta AI 앱을 열어 펌웨어를 업데이트하세요.")
        case .sdkUpdateRequired: updateHint = tr("This app version is too old for the glasses firmware – please update Minja.", "이 앱 버전이 안경 펌웨어보다 오래됐어요 – 민자를 새로 설치해 주세요.")
        default: updateHint = nil
        }
        device.addDeviceStateListener { [weak self] state in
            Task { @MainActor [weak self] in self?.apply(state) }
        }.store(in: deviceTokens)
    }

    private func apply(_ state: DeviceState) {
        // Temples open again or glasses reconnected → rebuild the gesture session
        let returned = (state.hingeState == .open && hingesOpen == false)
            || (state.linkState == .connected && !hasActiveDevice)
        batteryLevel = state.batteryLevel
        hasActiveDevice = state.linkState == .connected
        switch state.hingeState {
        case .open: hingesOpen = true
        case .closed: hingesOpen = false
        default: hingesOpen = nil
        }
        // The camera restarts at the next photo anyway – only the session for gestures comes back
        if returned { ensureGestureSession(resetRetries: true) }
    }

    static func modelName(_ type: DeviceType) -> String {
        switch type {
        case .rayBanMeta: return "Ray-Ban Meta"
        case .rayBanMetaOptics: return "Ray-Ban Meta Optics"
        case .metaRayBanDisplay: return "Meta Ray-Ban Display"
        case .oakleyMetaHSTN: return "Oakley Meta HSTN"
        case .oakleyMetaVanguard: return "Oakley Meta Vanguard"
        case .metaGlasses: return tr("Meta glasses", "Meta 안경")
        default: return tr("Unknown glasses", "알 수 없는 안경")
        }
    }

    // MARK: - Error texts

    private func handleUpdateRequirement(_ error: DeviceSessionError) async {
        guard error == .datAppOnTheGlassesUpdateRequired else { return }
        try? await wearables.openDATGlassesAppUpdate()
    }

    private func describe(_ error: DeviceSessionError) -> String {
        switch error {
        case .noEligibleDevice: return tr("No glasses found. Switch them on, open the temples, connected in the Meta AI app?", "안경을 찾지 못했어요. 전원을 켜고 안경다리를 펼친 뒤 Meta AI 앱 연결을 확인하세요.")
        case .sessionAlreadyExists: return tr("The glasses are already in use by another app.", "다른 앱이 이미 안경을 쓰고 있어요.")
        case .thermalCritical, .thermalEmergency: return tr("Glasses too warm – let them cool down briefly.", "안경이 너무 뜨거워요 – 잠시 식혀 주세요.")
        case .batteryCritical: return tr("Glasses battery almost empty – please charge.", "안경 배터리가 거의 없어요 – 충전해 주세요.")
        case .peakPowerShutdown: return tr("Glasses shut down due to a power spike – wait a moment.", "전력 급증으로 안경이 꺼졌어요 – 잠시 기다려 주세요.")
        case .datAppOnTheGlassesUpdateRequired: return tr("Update needed on the glasses – the Meta AI app will open.", "안경에 업데이트가 필요해요 – Meta AI 앱이 열려요.")
        case .insufficientSDKVersion: return tr("This app version is too old for the glasses – please update Minja.", "이 앱 버전이 안경보다 오래됐어요 – 민자를 새로 설치해 주세요.")
        case .dwaUnavailable, .dwaOutOfStuRange: return tr("Glasses software reports a problem – open the Meta AI app and update the glasses.", "안경 소프트웨어에 문제가 있어요 – Meta AI 앱을 열어 안경을 업데이트하세요.")
        default: return tr("Glasses session failed: \(error.localizedDescription)", "안경 연결에 실패했어요: \(error.localizedDescription)")
        }
    }

    private func describe(_ error: StreamError) -> String {
        switch error {
        case .deviceNotFound: return tr("Glasses not found. Switch them on and open the temples.", "안경을 찾지 못했어요. 전원을 켜고 안경다리를 펼쳐 주세요.")
        case .deviceNotConnected: return tr("Glasses disconnected – check Bluetooth.", "안경 연결이 끊겼어요 – 블루투스를 확인하세요.")
        case .permissionDenied: return tr("Camera permission missing – allow it in the Meta AI app.", "카메라 권한이 없어요 – Meta AI 앱에서 허용해 주세요.")
        case .hingesClosed: return tr("Temples closed – open them to continue.", "안경다리가 접혀 있어요 – 펼치면 이어져요.")
        case .thermalHot: return tr("Glasses too warm – stream paused.", "안경이 너무 뜨거워 영상을 멈췄어요.")
        case .batteryLow: return tr("Glasses battery low – please charge.", "안경 배터리가 부족해요 – 충전해 주세요.")
        case .peakPowerLimit: return tr("Power limit reached – wait a moment.", "전력 한도에 도달했어요 – 잠시 기다려 주세요.")
        case .timeout: return tr("Timed out – try again.", "시간이 초과됐어요 – 다시 시도해 주세요.")
        case .videoStreamingError, .audioStreamingError: return tr("Video stream interrupted – reconnect.", "영상이 끊겼어요 – 다시 연결해 주세요.")
        case .internalError: return tr("Internal SDK error – restart the app.", "SDK 내부 오류예요 – 앱을 다시 시작해 주세요.")
        default: return tr("Glasses error: \(error.localizedDescription)", "안경 오류: \(error.localizedDescription)")
        }
    }
}

/// Throttles JPEG generation (thread-safe, runs in the glasses listener).
final class FrameGate: @unchecked Sendable {
    private let lock = NSLock()
    private var frameInterval: TimeInterval = 1.0
    private var jpegQuality: CGFloat = 0.85
    private var lastCapture: Date = .distantPast

    func update(frameInterval: TimeInterval, jpegQuality: CGFloat) {
        lock.lock(); defer { lock.unlock() }
        self.frameInterval = frameInterval
        self.jpegQuality = jpegQuality
    }

    func jpegIfDue(_ image: UIImage) -> Data? {
        lock.lock()
        let now = Date()
        guard now.timeIntervalSince(lastCapture) >= frameInterval else {
            lock.unlock()
            return nil
        }
        lastCapture = now
        let quality = jpegQuality
        lock.unlock()
        return image.jpegData(compressionQuality: quality)
    }
}

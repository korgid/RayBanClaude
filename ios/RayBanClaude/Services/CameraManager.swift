import Foundation
@preconcurrency import AVFoundation
import CoreImage
import ImageIO
import UIKit

// MARK: - Detected QR/barcode

struct DetectedCode: Equatable {
    let type: String
    let value: String
    let timestamp: Date

    static func == (lhs: DetectedCode, rhs: DetectedCode) -> Bool {
        lhs.type == rhs.type && lhs.value == rhs.value
    }

    /// Readable name of the code type
    var typeLabel: String {
        type.replacingOccurrences(of: "org.iso.", with: "")
            .replacingOccurrences(of: "org.gs1.", with: "")
            .uppercased()
    }
}

// MARK: - iPhone camera

@MainActor
final class CameraManager: NSObject, ObservableObject, FrameSource {
    @Published private(set) var latestFrame: Data?
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var connectionStatus: FrameSourceStatus = .disconnected
    @Published private(set) var frameCount: Int = 0
    @Published var lastDetectedCode: DetectedCode?

    let sourceType: FrameSourceType = .iPhone
    nonisolated let captureSession = AVCaptureSession()

    private let videoOutput = AVCaptureVideoDataOutput()
    private let metadataOutput = AVCaptureMetadataOutput()
    /// All session changes run on this queue (Apple recommendation, does not block the UI)
    private nonisolated let sessionQueue = DispatchQueue(label: "camera.session")
    private nonisolated let processor = FrameProcessor()
    private var isConfigured = false
    private var starts = 0

    private var lastCodeValue: String?
    private var lastCodeTime: Date = .distantPast
    private let codeDebounceInterval: TimeInterval = 3.0

    private let supportedCodeTypes: [AVMetadataObject.ObjectType] = [
        .qr, .ean13, .ean8, .code128, .code39, .upce, .pdf417, .aztec, .dataMatrix,
    ]

    func configure(frameInterval: TimeInterval = 1.0, jpegQuality: CGFloat = 0.85) {
        processor.update(frameInterval: frameInterval, jpegQuality: jpegQuality)
    }

    func start() throws {
        if !isConfigured {
            try configureSession()
            isConfigured = true
        }
        connectionStatus = .connecting
        starts += 1
        let start = starts
        sessionQueue.async { [captureSession] in
            if !captureSession.isRunning { captureSession.startRunning() }
            let running = captureSession.isRunning
            Task { @MainActor [weak self] in
                // Stopped again meanwhile: its late answer must not say that the camera runs
                guard let self, self.starts == start else { return }
                self.isRunning = running
                self.connectionStatus = running ? .connected : .error(tr("Camera could not start", "카메라를 시작하지 못했어요"))
            }
        }
    }

    /// Always stops – even if startup is still in progress (a running startup used to be missed).
    func stop() {
        sessionQueue.async { [captureSession] in
            if captureSession.isRunning { captureSession.stopRunning() }
        }
        starts += 1
        isRunning = false
        // The next question must never be answered with this picture
        latestFrame = nil
        connectionStatus = .disconnected
    }

    /// Asks the first time. Without the permission the camera "runs" and delivers nothing but black
    static func mayUse() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

    func consumeFrame() -> Data? {
        latestFrame
    }

    func capturePhoto() async -> Data? {
        guard isRunning else { return nil }
        return await processor.nextFrame(quality: 0.92) ?? latestFrame
    }

    /// The iPhone camera runs as a viewfinder anyway while the app is open
    func prepareCapture() {}

    // MARK: - Setup

    private func configureSession() throws {
        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }
        captureSession.sessionPreset = .hd1920x1080

        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera),
              captureSession.canAddInput(input) else {
            throw CameraError.noCameraAvailable
        }
        captureSession.addInput(input)

        do {
            try camera.lockForConfiguration()
            camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
            camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            if camera.isExposureModeSupported(.continuousAutoExposure) { camera.exposureMode = .continuousAutoExposure }
            camera.unlockForConfiguration()
        } catch {
            print("[Camera] Device not configurable: \(error)")
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        processor.onFrame = { [weak self] jpeg in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return } // on its way when the camera was stopped
                self.latestFrame = jpeg
                self.frameCount += 1
            }
        }
        videoOutput.setSampleBufferDelegate(processor, queue: processor.queue)
        if captureSession.canAddOutput(videoOutput) {
            captureSession.addOutput(videoOutput)
        }
        // Portrait: without this rotation, images reached Claude rotated by 90°
        if let connection = videoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }

        if captureSession.canAddOutput(metadataOutput) {
            captureSession.addOutput(metadataOutput)
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
            metadataOutput.metadataObjectTypes = supportedCodeTypes.filter {
                metadataOutput.availableMetadataObjectTypes.contains($0)
            }
        }
    }

    fileprivate func handle(code value: String, type: String) {
        let now = Date()
        if value == lastCodeValue && now.timeIntervalSince(lastCodeTime) < codeDebounceInterval { return }
        lastCodeValue = value
        lastCodeTime = now
        lastDetectedCode = DetectedCode(type: type, value: value, timestamp: now)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

// MARK: - QR/barcode detection

extension CameraManager: AVCaptureMetadataOutputObjectsDelegate {
    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let code = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = code.stringValue else { return }
        let type = code.type.rawValue
        MainActor.assumeIsolated {
            handle(code: value, type: type)
        }
    }
}

// MARK: - Image processing (runs on its own queue, not on the main thread)

/// Converts camera frames to JPEG, throttled. One CIContext is reused
/// (a new one used to be created per frame – expensive).
final class FrameProcessor: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "camera.frames")
    var onFrame: ((Data) -> Void)?

    private let context = CIContext()
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private let lock = NSLock()
    private var frameInterval: TimeInterval = 1.0
    private var jpegQuality: CGFloat = 0.85
    private var lastCapture: Date = .distantPast
    private var waiter: (number: Int, quality: CGFloat, continuation: CheckedContinuation<Data?, Never>)?
    private var waiters = 0

    func update(frameInterval: TimeInterval, jpegQuality: CGFloat) {
        lock.lock(); defer { lock.unlock() }
        self.frameInterval = frameInterval
        self.jpegQuality = jpegQuality
    }

    /// Returns the next camera frame in high quality (waits at most 2 s).
    func nextFrame(quality: CGFloat) async -> Data? {
        await withCheckedContinuation { continuation in
            lock.lock()
            waiter?.continuation.resume(returning: nil)
            waiters += 1
            let number = waiters
            waiter = (number, quality, continuation)
            lock.unlock()
            queue.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.finishWaiter(with: nil, only: number)
            }
        }
    }

    /// - Parameter only: the time limit of one request must not end a later one
    private func finishWaiter(with data: Data?, only number: Int? = nil) {
        lock.lock()
        guard number == nil || waiter?.number == number else { return lock.unlock() }
        let pending = waiter
        waiter = nil
        lock.unlock()
        pending?.continuation.resume(returning: data)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        lock.lock()
        let now = Date()
        let pendingQuality = waiter?.quality
        let due = now.timeIntervalSince(lastCapture) >= frameInterval
        let quality = pendingQuality ?? jpegQuality
        if due || pendingQuality != nil { lastCapture = now }
        lock.unlock()
        guard due || pendingQuality != nil, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let image = CIImage(cvPixelBuffer: buffer)
        let options = [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): quality]
        guard let jpeg = context.jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else { return }
        if pendingQuality != nil { finishWaiter(with: jpeg) }
        onFrame?(jpeg)
    }
}

enum CameraError: LocalizedError {
    case noCameraAvailable

    var errorDescription: String? {
        switch self {
        case .noCameraAvailable: return tr("No camera available", "사용할 수 있는 카메라가 없어요")
        }
    }
}

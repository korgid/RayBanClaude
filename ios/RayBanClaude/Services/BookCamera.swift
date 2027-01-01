@preconcurrency import AVFoundation
import UIKit

/// The iPhone photographs the book, for listening with other earphones than the glasses (user, 2027-01-01). The camera runs only
/// while its page is open: before, choosing the iPhone kept it on all the time, with a picture over the text and a warm battery.
@MainActor
final class BookCamera: NSObject, ObservableObject {
    enum State { case starting, ready, shooting, refused, failed }
    @Published private(set) var state = State.starting

    nonisolated let session = AVCaptureSession()
    private nonisolated let output = AVCapturePhotoOutput()
    private nonisolated let queue = DispatchQueue(label: "book-camera")
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var isConfigured = false
    private var whenShot: ((Data?) -> Void)?

    func start() async {
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            state = .refused
            return
        }
        guard isConfigured || configure() else {
            state = .failed
            return
        }
        let (session, queue) = (session, queue)
        let runs = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            queue.async {
                if !session.isRunning { session.startRunning() }
                done.resume(returning: session.isRunning)
            }
        }
        state = runs ? .ready : .failed
    }

    func stop() {
        let (session, queue) = (session, queue)
        queue.async { if session.isRunning { session.stopRunning() } }
        state = .starting
    }

    /// - Parameter goesOn: several pages, so the camera stays ready
    func shoot(goesOn: Bool = false, _ done: @escaping (Data?) -> Void) {
        guard state == .ready else { return }
        // Coming back from another app, or a video call has the camera: without a running picture iOS ends the whole app here
        guard session.isRunning, let active = output.connection(with: .video), active.isActive, active.isEnabled else {
            done(nil)
            Task { await start() }
            return
        }
        state = .shooting
        whenShot = done
        staysReady = goesOn
        // The book is held upright or across; the text has to stand upright either way
        if let connection = output.connection(with: .video), let angle = rotation?.videoRotationAngleForHorizonLevelCapture, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        let settings = output.availablePhotoCodecTypes.contains(.hevc) ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc]) : AVCapturePhotoSettings()
        settings.flashMode = .off
        output.capturePhoto(with: settings, delegate: self)
    }

    private func configure() -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // The voice goes on while the book is photographed
        session.automaticallyConfiguresApplicationAudioSession = false
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        if (try? camera.lockForConfiguration()) != nil {
            if camera.isFocusModeSupported(.continuousAutoFocus) { camera.focusMode = .continuousAutoFocus }
            camera.unlockForConfiguration()
        }
        rotation = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        isConfigured = true
        return true
    }

    private var staysReady = false

    private func shot(_ picture: Data?) {
        state = picture == nil || staysReady ? .ready : .starting
        let done = whenShot
        whenShot = nil
        done?(picture)
    }
}

extension BookCamera: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let picture = error == nil ? photo.fileDataRepresentation() : nil
        Task { @MainActor [weak self] in self?.shot(picture) }
    }
}

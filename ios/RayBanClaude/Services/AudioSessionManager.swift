import Foundation
import AVFoundation

/// Manages the audio session for speaking and listening.
///
/// Important for Ray-Ban Meta Gen 2: the session is configured only ONCE as
/// `.playAndRecord` + Bluetooth HFP and is not switched constantly afterwards –
/// Meta advises against reconfiguring the AVAudioSession while a glasses session
/// is open (otherwise it results in “Device unavailable”).
final class AudioSessionManager {
    static let shared = AudioSessionManager()

    private let options: AVAudioSession.CategoryOptions = [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP]
    /// Meeting: no Bluetooth voice link (HFP) at all. Only then does iOS combine the iPhone's own microphone with
    /// sound on the glasses (A2DP); with HFP allowed, choosing the iPhone microphone sends the sound to the iPhone
    /// speaker. No `.defaultToSpeaker` either: without glasses the sound must never go out loud into the room.
    private let meetingOptions: AVAudioSession.CategoryOptions = [.allowBluetoothA2DP]

    private init() {
        setupNotifications()
    }

    /// Meeting briefing: listen with the iPhone's own microphone (it lies on the table and hears the whole room –
    /// the glasses microphone is built for the wearer's voice only) while the sound stays on the glasses.
    /// Takes effect with the next `configureForVoiceChat()`.
    var meetingMic = false

    /// Voice chat with Bluetooth microphone (glasses). Idempotent: changes nothing if already suitable.
    func configureForVoiceChat() throws {
        let session = AVAudioSession.sharedInstance()
        // `.voiceChat` filters out everything but a near voice – wrong for a room, so the meeting uses `.default`
        let mode: AVAudioSession.Mode = meetingMic ? .default : .voiceChat
        let wanted = meetingMic ? meetingOptions : options
        let alreadyConfigured = session.category == .playAndRecord
            && session.mode == mode
            && session.categoryOptions.isSuperset(of: wanted)
            && (!meetingMic || !session.categoryOptions.contains(.allowBluetoothHFP))
        if !alreadyConfigured {
            try session.setCategory(.playAndRecord, mode: mode, options: wanted)
        }
        try session.setActive(true)
        sessionActive = true
        routeToBluetoothMicIfAvailable()
        recheckRouteSoon()
    }

    /// Order for microphone and speaker: Ray-Ban Meta → other Bluetooth headset → iPhone.
    /// With Bluetooth voice connections (HFP), the speaker automatically follows the microphone.
    func routeToBluetoothMicIfAvailable() {
        let session = AVAudioSession.sharedInstance()
        guard let inputs = session.availableInputs else { return }
        let current = session.currentRoute.inputs.first

        // Meeting: the iPhone microphone listens; with it the sound goes to the glasses over Bluetooth audio (A2DP)
        if meetingMic {
            if let builtIn = inputs.first(where: { $0.portType == .builtInMic }), current?.uid != builtIn.uid {
                setPreferred(builtIn, in: session)
            }
            return
        }

        // 1. The glasses always take priority – also over car, AirPods & co.
        if let glasses = inputs.first(where: isGlasses) {
            rememberGlasses(glasses)
            if current?.uid != glasses.uid { setPreferred(glasses, in: session) }
            return
        }
        // 2. Otherwise another Bluetooth headset, if one is already active or available
        if let current, Self.isBluetooth(current) { return }
        if let headset = inputs.first(where: { $0.portType == .bluetoothHFP }) ?? inputs.first(where: { $0.portType == .bluetoothLE }) {
            setPreferred(headset, in: session)
            return
        }
        print("[Audio] No glasses and no Bluetooth microphone – using the iPhone")
    }

    // MARK: - Recognizing the glasses (name, name from the Meta app, remembered port)

    private static let glassesUIDKey = "RayBanClaudeGlassesPortUID"
    private static let glassesHintKey = "RayBanClaudeGlassesNameHint"
    private static let settleDelay: TimeInterval = 0.6
    private var sessionActive = false

    /// Name of the glasses as the Meta SDK reports it – kept, because the SDK session is only open for photos
    var glassesNameHint: String? {
        get { UserDefaults.standard.string(forKey: Self.glassesHintKey) }
        set {
            guard let name = newValue?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return }
            UserDefaults.standard.set(name, forKey: Self.glassesHintKey)
        }
    }

    private func isGlasses(_ port: AVAudioSessionPortDescription) -> Bool {
        guard Self.isBluetooth(port) else { return false }
        if Self.isMetaGlasses(port) { return true }
        if port.uid == UserDefaults.standard.string(forKey: Self.glassesUIDKey) { return true }
        guard let hint = glassesNameHint?.lowercased() else { return false }
        let name = port.portName.lowercased()
        return name.contains(hint) || hint.contains(name)
    }

    /// Once recognized, the glasses are found again by their port even if the name is changed later
    private func rememberGlasses(_ port: AVAudioSessionPortDescription) {
        guard UserDefaults.standard.string(forKey: Self.glassesUIDKey) != port.uid else { return }
        UserDefaults.standard.set(port.uid, forKey: Self.glassesUIDKey)
    }

    /// The car often grabs the route a moment after activation – look once more when things have settled
    private func recheckRouteSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { [weak self] in
            guard let self, self.sessionActive else { return }
            self.routeToBluetoothMicIfAvailable()
        }
    }

    /// Bluetooth is around but the sound is not on the glasses → one line saying where it is instead
    func foreignRouteNote() -> String? {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        if meetingMic { return nil } // the iPhone microphone is wanted there
        if route.inputs.contains(where: isGlasses) { return nil }
        let outputs = route.outputs.map(\.portName).joined(separator: ", ")
        let around = (session.availableInputs ?? []).filter { $0.portType != .builtInMic }.map(\.portName)
        let foreign = route.outputs.contains { $0.portType != .builtInSpeaker && $0.portType != .builtInReceiver }
        guard foreign || !around.isEmpty else { return nil }
        let list = around.isEmpty ? "–" : around.joined(separator: ", ")
        return tr("Sound is on \(outputs), not on the glasses (available: \(list))", "소리가 안경이 아니라 \(outputs)(으)로 나가요 (연결된 기기: \(list))")
    }

    private func setPreferred(_ input: AVAudioSessionPortDescription, in session: AVAudioSession) {
        do {
            try session.setPreferredInput(input)
            print("[Audio] Microphone and speaker: \(input.portName)")
        } catch {
            print("[Audio] Switching to \(input.portName) failed: \(error)")
        }
    }

    private static func isBluetooth(_ port: AVAudioSessionPortDescription) -> Bool {
        port.portType == .bluetoothHFP || port.portType == .bluetoothLE
    }

    /// Ray-Ban Meta / Oakley Meta is recognized by the Bluetooth device name
    static func isMetaGlasses(_ port: AVAudioSessionPortDescription) -> Bool {
        guard isBluetooth(port) else { return false }
        let name = port.portName.lowercased()
        return ["ray-ban", "rayban", "ray ban", "meta", "oakley", "wayfarer", "headliner", "skyler", "hstn", "vanguard", "adventurer"].contains { name.contains($0) }
    }

    /// Sound goes to glasses, earphones or a headset – not out loud through the iPhone
    var outputIsPrivate: Bool {
        let loud: Set<AVAudioSession.Port> = [.builtInSpeaker, .builtInReceiver]
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return !outputs.isEmpty && !outputs.contains { loud.contains($0.portType) }
    }

    var isBluetoothInputActive: Bool {
        AVAudioSession.sharedInstance().currentRoute.inputs.contains(where: Self.isBluetooth)
    }

    /// For display: what are the microphone and voice currently routed through?
    var currentRouteLabel: String {
        let route = AVAudioSession.sharedInstance().currentRoute
        guard let input = route.inputs.first else { return "–" }
        if isGlasses(input) { return tr("Glasses (\(input.portName))", "안경 (\(input.portName))") }
        return Self.isBluetooth(input) ? input.portName : "iPhone"
    }

    func deactivate() {
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleRouteChange),
            name: AVAudioSession.routeChangeNotification, object: nil
        )
    }

    @objc private func handleRouteChange(notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        // Between conversations the app holds nothing – then routes are none of its business
        guard sessionActive else { return }
        // Glasses (back) or route changed externally → take the glasses back
        if reason == .newDeviceAvailable || reason == .override || reason == .routeConfigurationChange {
            routeToBluetoothMicIfAvailable()
        }
    }

    @objc private func handleInterruption(notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            NotificationCenter.default.post(name: .audioInterruptionBegan, object: nil)
        case .ended:
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            if AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) {
                try? configureForVoiceChat()
                NotificationCenter.default.post(name: .audioInterruptionEnded, object: nil)
            }
        @unknown default:
            break
        }
    }
}

extension Notification.Name {
    static let audioInterruptionBegan = Notification.Name("audioInterruptionBegan")
    static let audioInterruptionEnded = Notification.Name("audioInterruptionEnded")
}

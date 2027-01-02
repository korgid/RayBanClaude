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

    /// Beside a running route or video: this app's sound mixes with the other app instead of stopping it, and the
    /// iPhone's own microphone listens. With the glasses' microphone iOS would turn their music into phone sound.
    private let besideOptions: AVAudioSession.CategoryOptions = [.mixWithOthers, .allowBluetoothA2DP, .defaultToSpeaker]

    /// Listening goes on while KakaoNavi, KakaoMap or YouTube plays. Takes effect with the next `configureForVoiceChat()`
    var beside = false
    /// Reading aloud: the iPhone's own microphone runs from the start to the end, because iOS lets no app switch it on behind a
    /// locked screen, and the user is asked after every page. The glasses' microphone stays free for "Hey Meta".
    var hearsReader: Bool { beside && readerMic }
    private var readerMic = false

    func hearReader() {
        leaveQuiet()
        beside = true
        readerMic = true
    }

    /// A book is read and the user wants earphone buttons and the lock screen to work for it: then the sound must not mix with others.
    /// Navigation still speaks in between, because it mixes by itself
    var ownsButtons = false

    /// Behind a locked screen iOS may refuse a sound that does not mix: then better without the buttons than without the voice
    private func activate(_ session: AVAudioSession) throws {
        giveBackTurn += 1 // a giving back that is still being tried must not take the sound from what begins now
        if !session.categoryOptions.contains(.mixWithOthers), session.isOtherAudioPlaying { stoppedOthers = true }
        do { try session.setActive(true) } catch {
            guard ownsButtons, quiet || hearsReader else { throw error }
            try session.setCategory(session.category, mode: session.mode, options: session.categoryOptions.union(.mixWithOthers))
            try session.setActive(true)
        }
    }

    private init() {
        setupNotifications()
    }

    /// Meeting briefing: listen with the iPhone's own microphone (it lies on the table and hears the whole room –
    /// the glasses microphone is built for the wearer's voice only) while the sound stays on the glasses.
    /// Takes effect with the next `configureForVoiceChat()`.
    var meetingMic = false

    /// Reading aide between two explanations: the app only speaks. No microphone and no phone link, so music, the touchpad
    /// and "Hey Meta" work as usual. A silent sound keeps the app running while the iPhone is locked.
    private(set) var quiet = false
    private var silence: AVAudioPlayer?

    func enterQuiet() {
        // The microphone's session is given back first: that also lets interrupted music go on
        if !quiet { deactivate(keepsSession: holdsMusic) }
        quiet = true
        try? configureForVoiceChat()
    }

    /// Asked every second while reading. With a locked iPhone iOS stops the whole app – timer, camera and voice – as soon as
    /// it makes no sound, so a silence that has stopped (route change, failed start) is started again.
    func keepQuiet() {
        guard quiet, !interrupted, silence?.isPlaying != true || !sessionActive else { return }
        silence = nil
        try? configureForVoiceChat()
    }

    /// The microphone is wanted again (or everything is let go)
    func leaveQuiet() {
        quiet = false
        silence?.stop()
        silence = nil
    }

    private func configureQuiet(_ session: AVAudioSession) throws {
        if session.category != .playback || session.categoryOptions.contains(.mixWithOthers) == ownsButtons {
            try session.setCategory(.playback, mode: .default, options: ownsButtons ? [] : [.mixWithOthers])
        }
        try activate(session)
        sessionActive = true
        interrupted = false
        guard silence?.isPlaying != true else { return }
        silence = try AVAudioPlayer(data: Chime.silence)
        silence?.numberOfLoops = -1
        silence?.play()
    }

    /// Voice chat with Bluetooth microphone (glasses). Idempotent: changes nothing if already suitable.
    func configureForVoiceChat() throws {
        let session = AVAudioSession.sharedInstance()
        if quiet { return try configureQuiet(session) }
        // `.voiceChat` filters out everything but a near voice – wrong for a room, so the meeting uses `.default`
        let mode: AVAudioSession.Mode = usesOwnMic ? .default : .voiceChat
        let wanted = meetingMic ? meetingOptions : hearsReader && ownsButtons ? besideOptions.subtracting(.mixWithOthers) : beside ? besideOptions : options
        let alreadyConfigured = session.category == .playAndRecord
            && session.mode == mode
            && session.categoryOptions.isSuperset(of: wanted)
            && (!usesOwnMic || !session.categoryOptions.contains(.allowBluetoothHFP))
            && (!meetingMic || !session.categoryOptions.contains(.defaultToSpeaker)) // left over from a reading: explanations would go out loud into the room
            && session.categoryOptions.contains(.mixWithOthers) == wanted.contains(.mixWithOthers)
        if !alreadyConfigured {
            try session.setCategory(.playAndRecord, mode: mode, options: wanted)
        }
        // While the microphone is on, iOS holds back every vibration, and no button could be felt during a reading
        // (user, 2027-01-01). Not in a meeting or a conversation: the microphone would hear it
        if session.allowHapticsAndSystemSoundsDuringRecording != hearsReader { try? session.setAllowHapticsAndSystemSoundsDuringRecording(hearsReader) }
        // Say before switching on which device is wanted: otherwise iOS opens the last one first, and the car
        // shows a phone call for a moment although the sound belongs on the glasses
        if !sessionActive { routeToBluetoothMicIfAvailable() }
        try activate(session)
        sessionActive = true
        interrupted = false
        if place != .automatic { UserDefaults.standard.set(Date(), forKey: Self.placeUsedKey) }
        routeToBluetoothMicIfAvailable()
        recheckRouteSoon()
    }

    /// Order for microphone and speaker: Ray-Ban Meta → other Bluetooth device → iPhone.
    /// With a car connected the car comes first. The user can choose the glasses or the other device (`choose`).
    /// With Bluetooth voice connections (HFP), the speaker automatically follows the microphone.
    func routeToBluetoothMicIfAvailable() {
        guard !quiet else { return } // nothing listens
        let session = AVAudioSession.sharedInstance()
        guard let inputs = session.availableInputs else { return }
        let current = session.currentRoute.inputs.first

        // Meeting: the iPhone microphone listens; with it the sound goes to the glasses over Bluetooth audio (A2DP)
        if usesOwnMic {
            if let builtIn = inputs.first(where: { $0.portType == .builtInMic }), current?.uid != builtIn.uid {
                setPreferred(builtIn, in: session)
            }
            return
        }

        if let glasses = inputs.first(where: isGlasses) { rememberGlasses(glasses) }
        guard let target = ListeningPlanner.target(available: inputs.map(device), current: current.map(device), place: place) else {
            print("[Audio] No glasses and no Bluetooth microphone – using the iPhone")
            return
        }
        guard current?.uid != target.id, let port = inputs.first(where: { $0.uid == target.id }) else { return }
        setPreferred(port, in: session)
    }

    /// The iPhone's own microphone listens, whatever is connected
    private var usesOwnMic: Bool { meetingMic || beside }

    /// Only the user hears the sound: glasses, earphones, a headset – no car, no speaker, not the iPhone itself
    var soundIsOnEars: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { port in
            ListeningPlanner.isOnEars(Self.output(port), name: port.portName, isGlasses: isGlasses(port) || isGlassesSound(port), isLoud: loudPorts.contains(port.uid))
        }
    }

    private static func output(_ port: AVAudioSessionPortDescription) -> ListeningPlanner.Output {
        switch port.portType {
        case .builtInSpeaker, .builtInReceiver: return .iPhone
        case .headphones: return .cable
        case .bluetoothHFP: return .voiceLink
        case .bluetoothA2DP: return .musicLink
        case .bluetoothLE: return .lowEnergy
        case .carAudio: return .car
        default: return .unknown
        }
    }

    /// The same glasses as music sound: another port with the same name
    private func isGlassesSound(_ port: AVAudioSessionPortDescription) -> Bool {
        let name = port.portName.lowercased()
        if Self.isGlassesName(name) { return true }
        guard let hint = glassesNameHint?.lowercased(), !name.isEmpty else { return false }
        return name.contains(hint) || hint.contains(name)
    }

    /// Bluetooth devices of unknown kind through which the microphone has heard the app itself: loudspeakers, until the app is started again
    private var loudPorts: Set<String> = []
    private var echoes: [String: Int] = [:]
    private static let echoesOfSpeaker = 2
    func heardItself() {
        AVAudioSession.sharedInstance().currentRoute.outputs.filter { $0.portType == .bluetoothA2DP }.forEach { port in
            echoes[port.uid, default: 0] += 1
            if echoes[port.uid, default: 0] >= Self.echoesOfSpeaker { loudPorts.insert(port.uid) }
        }
    }

    /// Out of the iPhone itself, for everybody to hear
    var soundIsOnIPhone: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { [.builtInSpeaker, .builtInReceiver].contains($0.portType) }
    }

    // MARK: - Glasses or another Bluetooth device

    private static let placeKey = "RayBanClaudeListeningPlace"
    private static let placeUsedKey = "RayBanClaudeListeningPlaceUsed"
    /// The choice changed or has run out (called on the main thread)
    var onPlaceChanged: (() -> Void)?
    /// Earphones pulled out, glasses or another device gone (called on the main thread)
    var onDeviceGone: (() -> Void)?

    /// Where the user wants to hear the app; without a choice a car comes first, otherwise the glasses
    var place: ListeningPlace {
        let defaults = UserDefaults.standard
        return ListeningPlanner.place(stored: defaults.string(forKey: Self.placeKey).flatMap(ListeningPlace.init(rawValue:)),
                                      lastUsed: defaults.object(forKey: Self.placeUsedKey) as? Date, now: Date())
    }

    /// For the button: always one of the two
    var shownPlace: ListeningPlace {
        ListeningPlanner.shown(place: place, available: (AVAudioSession.sharedInstance().availableInputs ?? []).map(device))
    }

    enum SwitchResult {
        /// Selected; `settle()` tells whether iOS really went there
        case selected
        /// Nothing is open right now: it counts from the next conversation on
        case stored
        case glassesMissing
        case otherMissing
        /// A meeting is heard through the iPhone microphone; the choice counts afterwards
        case afterMeeting
    }

    @discardableResult
    func choose(_ wanted: ListeningPlace) -> SwitchResult {
        guard sessionActive, !interrupted, !usesOwnMic, !quiet else {
            store(wanted)
            return meetingMic ? .afterMeeting : .stored
        }
        let kinds = (AVAudioSession.sharedInstance().availableInputs ?? []).map { device($0).kind }
        // What is not there cannot be chosen – the old choice stays
        if wanted == .glasses, !kinds.contains(.glasses) { return .glassesMissing }
        if wanted == .other, !kinds.contains(where: \.isOther) { return .otherMissing }
        store(wanted)
        routeToBluetoothMicIfAvailable()
        return .selected
    }

    private func store(_ wanted: ListeningPlace) {
        UserDefaults.standard.set(wanted.rawValue, forKey: Self.placeKey)
        UserDefaults.standard.set(Date(), forKey: Self.placeUsedKey)
        DispatchQueue.main.async { [weak self] in self?.onPlaceChanged?() }
    }

    /// Waits until the sound is where it belongs (a Bluetooth voice link takes a moment to open); false = iOS did not go there
    func settle() async -> Bool {
        for step in 0..<Self.settleTries {
            if isOnTarget { return true }
            if step % Self.settleRetryEvery == Self.settleRetryEvery - 1 { routeToBluetoothMicIfAvailable() }
            try? await Task.sleep(nanoseconds: Self.settleStep)
        }
        return isOnTarget
    }

    private static let settleTries = 50
    private static let settleRetryEvery = 12
    private static let settleStep: UInt64 = 40_000_000 // short: the listening tone waits for this

    private var isOnTarget: Bool {
        if usesOwnMic || quiet { return true }
        let session = AVAudioSession.sharedInstance()
        let current = session.currentRoute.inputs.first
        let target = ListeningPlanner.target(available: (session.availableInputs ?? []).map(device), current: current.map(device), place: place)
        return target == nil || target?.id == current?.uid
    }

    private func device(_ port: AVAudioSessionPortDescription) -> ListeningPlanner.Device {
        let kind: ListeningPlanner.Kind
        if isGlasses(port) {
            kind = .glasses
        } else if port.portType == .carAudio {
            kind = .car
        } else if port.portType == .bluetoothHFP {
            kind = ListeningPlanner.kindOfVoiceDevice(name: port.portName)
        } else {
            kind = port.portType == .bluetoothLE ? .headset : .phone
        }
        return ListeningPlanner.Device(id: port.uid, kind: kind)
    }

    // MARK: - Recognizing the glasses (name, name from the Meta app, remembered port)

    private static let glassesUIDKey = "RayBanClaudeGlassesPortUID"
    private static let glassesHintKey = "RayBanClaudeGlassesNameHint"
    private static let settleDelay: TimeInterval = 0.6
    private var sessionActive = false
    /// The app has the sound right now: not given back, not taken by a call
    var holdsSound: Bool { sessionActive && !interrupted }
    /// A call or another app has the audio – until it is given back, the app chooses no devices
    private var interrupted = false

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
        guard !name.isEmpty else { return false }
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
            guard let self, self.sessionActive, !self.interrupted else { return }
            let around = (AVAudioSession.sharedInstance().availableInputs ?? []).map(self.device)
            if self.place != .automatic, ListeningPlanner.choiceIsOver(available: around) { self.store(.automatic) }
            self.routeToBluetoothMicIfAvailable()
        }
    }

    /// Bluetooth is around but the sound is not on the glasses → one line saying where it is instead
    func foreignRouteNote() -> String? {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        if usesOwnMic || quiet { return nil } // the iPhone microphone is wanted there
        if route.inputs.contains(where: isGlasses) { return nil }
        if let other = route.inputs.first(where: { device($0).kind.isOther }), (session.availableInputs ?? []).contains(where: isGlasses) {
            return tr("Sound is on \(other.portName). Say “listen on the glasses” to switch.",
                      "다른 블루투스 기기(\(other.portName))로 들려 드려요. “안경으로 듣기”라고 하면 안경으로 바뀌어요.")
        }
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
        return isGlassesName(port.portName.lowercased())
    }
    private static func isGlassesName(_ name: String) -> Bool {
        ["ray-ban", "rayban", "ray ban", "meta", "oakley", "wayfarer", "headliner", "skyler", "hstn", "vanguard", "adventurer"].contains { name.contains($0) }
    }

    /// Sound goes to glasses, earphones or a headset – not into the room through the iPhone, a Bluetooth speaker or a car
    var outputIsPrivate: Bool { soundIsOnEars && !soundIsOnIPhone }

    var isBluetoothInputActive: Bool {
        AVAudioSession.sharedInstance().currentRoute.inputs.contains(where: Self.isBluetooth)
    }

    /// For display: where the sound comes out. The microphone can be the iPhone's while the sound is in the earphones
    var currentRouteLabel: String {
        let route = AVAudioSession.sharedInstance().currentRoute
        guard let output = route.outputs.first ?? route.inputs.first else { return "–" }
        if isGlasses(output) { return tr("Glasses (\(output.portName))", "안경 (\(output.portName))") }
        switch output.portType {
        case .builtInSpeaker, .builtInReceiver, .builtInMic: return "iPhone"
        case .headphones, .headsetMic: return tr("Earphones with a cable", "줄 이어폰")
        case .carAudio: return tr("Car (\(output.portName))", "차 (\(output.portName))")
        default: return tr("Bluetooth (\(output.portName))", "블루투스 (\(output.portName))")
        }
    }

    /// While a book is read music stays stopped, and it goes on when the reading is over (user, 2027-01-01). iOS tells the
    /// music app that it may play again when this app gives the sound back, so until then it is not given back in between
    private(set) var holdsMusic = false

    func stopMusic() {
        holdsMusic = true
        let session = AVAudioSession.sharedInstance()
        guard session.isOtherAudioPlaying else { return }
        giveBackTurn += 1
        stoppedOthers = true
        // For a moment a sound that does not mix: that is what stops the others
        let isOpen = session.category == .playAndRecord || session.category == .playback
        try? session.setCategory(isOpen ? session.category : .playback, mode: isOpen ? session.mode : .default,
                                 options: isOpen ? session.categoryOptions.subtracting(.mixWithOthers) : [])
        try? session.setActive(true)
        // What comes next sets up its own sound; a reading that is running already goes back to it
        if quiet || beside { try? configureForVoiceChat() }
    }

    /// - Parameter keepsSession: only another way of using the sound comes next
    /// - Parameter resumeOthers: tell the app that was interrupted (music, the Claude app) that it may go on
    func deactivate(resumeOthers: Bool = true, keepsSession: Bool = false) {
        sessionActive = false
        beside = false
        readerMic = false
        leaveQuiet()
        guard !keepsSession else { return }
        holdsMusic = false
        ownsButtons = false
        madeSound = false
        giveBackTurn += 1
        let stopped = stoppedOthers
        stoppedOthers = false
        giveBack(resumeOthers: resumeOthers, turn: giveBackTurn, tries: 0)
        if stopped, resumeOthers { onMusicMayGoOn?() }
    }

    // MARK: - Music goes on when a function is over

    /// Other sound was playing when this app took over
    private var stoppedOthers = false
    /// A tone was played while the app held nothing: iOS has given it the sound all the same
    private var madeSound = false
    /// Counts taking and giving back, so that a late try does not hit what has begun since
    private var giveBackTurn = 0
    /// Something has to be given back before music can go on
    var owesSound: Bool { holdsSound || (madeSound && !interrupted) }
    /// The sound was given back to music that had been playing before
    var onMusicMayGoOn: (() -> Void)?

    /// Before a tone: played without a session of this app it stops music, too
    func toneStarts() {
        giveBackTurn += 1
        guard !sessionActive else { return }
        madeSound = true
        if AVAudioSession.sharedInstance().isOtherAudioPlaying { stoppedOthers = true }
    }

    /// With a voice or tone just fading out iOS answers "busy" (Apple's forum 759553), and music might never hear that it may go on
    private func giveBack(resumeOthers: Bool, turn: Int, tries: Int) {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: resumeOthers ? .notifyOthersOnDeactivation : [])
        } catch {
            print("[Audio] Giving the sound back, try \(tries + 1): \(error)")
            guard let wait = MusicReturn.wait(afterTry: tries) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self, self.giveBackTurn == turn else { return }
                self.giveBack(resumeOthers: resumeOthers, turn: turn, tries: tries + 1)
            }
        }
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
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleReset),
            name: AVAudioSession.mediaServicesWereResetNotification, object: nil
        )
    }

    /// iOS has started its sound service anew (rare): every player and microphone made before is dead. Without this the app
    /// showed "listening" or went on with a reading nobody heard, until it was closed. Treated like a short interruption
    @objc private func handleReset(notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.silence = nil
            guard self.sessionActive else { return }
            self.interrupted = true
            NotificationCenter.default.post(name: .audioInterruptionBegan, object: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.afterReset) { [weak self] in
                guard let self else { return }
                if self.sessionActive { try? self.configureForVoiceChat() }
                NotificationCenter.default.post(name: .audioInterruptionEnded, object: nil)
            }
        }
    }
    private static let afterReset: TimeInterval = 0.5

    @objc private func handleRouteChange(notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        // Between conversations the app holds nothing – then routes are none of its business
        guard sessionActive, !interrupted else { return }
        // Glasses or another device (back), one of them gone, or route changed externally → back to the wanted device
        if [.newDeviceAvailable, .oldDeviceUnavailable, .override, .routeConfigurationChange].contains(reason) {
            routeToBluetoothMicIfAvailable()
            DispatchQueue.main.async { [weak self] in self?.onPlaceChanged?() }
            // Only when it was heard there: glasses that are folded while the speaker is listened to change nothing
            let before = notification.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription
            let wasElsewhere = before?.outputs.contains { ![.builtInSpeaker, .builtInReceiver].contains($0.portType) } ?? false
            if reason == .oldDeviceUnavailable, wasElsewhere { DispatchQueue.main.async { [weak self] in self?.onDeviceGone?() } }
        }
    }

    @objc private func handleInterruption(notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            interrupted = true
            NotificationCenter.default.post(name: .audioInterruptionBegan, object: nil)
        case .ended:
            let optionsRaw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            // A meeting goes on in any case: the other app is done, and nobody would switch the listening on again
            if meetingMic || quiet || hearsReader || AVAudioSession.InterruptionOptions(rawValue: optionsRaw).contains(.shouldResume) {
                // Only if the app still holds the audio. After a call it used to be switched on again although the
                // conversation was over – the car then showed a phone call that did not exist
                if sessionActive { try? configureForVoiceChat() }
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

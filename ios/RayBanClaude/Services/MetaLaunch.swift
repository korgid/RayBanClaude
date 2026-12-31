import Foundation
import MWDATCore

/// "Hey Meta, open the Minja app": the glasses themselves listen for it, so this app never has to hold their microphone
/// to be called. Meta's voice invocations are experimental (SDK 1.0 and later) and need no glasses session, camera or
/// microphone, only this channel. It is opened once the app is registered, follows the glasses, and is opened again
/// when it drops – as in Meta's BirdSpotter example.
@MainActor
final class MetaLaunch {
    /// Meta AI has asked for this app. The invocation is already answered.
    var onLaunch: (() -> Void)?
    /// For the conversation: only what tells why a call does not arrive
    var onNote: ((String) -> Void)?

    private static let retryFloor: UInt64 = 1_000_000_000
    private static let retryCeiling: UInt64 = 60_000_000_000

    private var work: Task<Void, Never>?
    private var ending: Task<Void, Never>?
    private var stream: VoiceInvocationsStream?
    private var listeningOn: DeviceIdentifier?
    private var tokens: [any AnyListenerToken] = []
    private var linkTokens: [any AnyListenerToken] = []
    private var drop: AsyncStream<Void>.Continuation?
    private var noted = false

    func follow(enabled: Bool) {
        guard enabled, WearablesSupport.isConfigured else {
            work?.cancel()
            ending = work ?? ending
            work = nil
            return
        }
        guard work == nil else { return }
        let before = ending
        work = Task { [weak self] in
            await before?.value // switched off and on again: the old channel is closed first
            var pause = Self.retryFloor
            while !Task.isCancelled {
                await Self.waitUntilRegistered()
                guard !Task.isCancelled, let self else { return }
                let opened = Date()
                await self.listenUntilDrop()
                // A channel that held for a while starts over with the short pause
                if Date().timeIntervalSince(opened) > Double(Self.retryCeiling) / 1_000_000_000 { pause = Self.retryFloor }
                try? await Task.sleep(nanoseconds: pause)
                pause = min(pause * 2, Self.retryCeiling)
            }
        }
    }

    /// Meta AI passes a call only to a registered app
    private static func waitUntilRegistered() async {
        if Wearables.shared.registrationState == .registered { return }
        for await state in Wearables.shared.registrationStateStream() where state == .registered { return }
    }

    private func listenUntilDrop() async {
        guard let stream = try? VoiceInvocationsStream(wearables: Wearables.shared) else { return }
        self.stream = stream
        let (drops, drop) = AsyncStream<Void>.makeStream()
        self.drop = drop
        tokens = [
            stream.invocationsPublisher.listen { [weak self] invocation in
                Task { @MainActor in await self?.answer(invocation) }
            },
            stream.errorPublisher.listen { [weak self] error in
                let reason = error.description
                Task { @MainActor in self?.dropped(reason) }
            },
        ]
        let roster = Task { [weak self] in
            for await devices in Wearables.shared.devicesStream() {
                guard let self, !Task.isCancelled else { return }
                await self.watchLinks(of: devices)
                self.startOnGlasses()
            }
        }
        for await _ in drops { break }
        roster.cancel()
        if listeningOn != nil { stream.stop() }
        listeningOn = nil
        self.stream = nil
        self.drop = nil
        for token in tokens + linkTokens { await token.cancel() }
        tokens = []
        linkTokens = []
    }

    /// The glasses are listed a moment before their link is up, and a start in between fails: each change asks again
    private func watchLinks(of devices: [DeviceIdentifier]) async {
        for token in linkTokens { await token.cancel() }
        linkTokens = devices.compactMap { Wearables.shared.deviceForIdentifier($0) }.map { device in
            device.addLinkStateListener { [weak self] _ in
                Task { @MainActor in self?.startOnGlasses() }
            }
        }
    }

    private func startOnGlasses() {
        guard let stream else { return }
        let connected = Wearables.shared.devices.first { Wearables.shared.deviceForIdentifier($0)?.linkState == .connected }
        guard let connected else {
            if listeningOn != nil { stream.stop() }
            listeningOn = nil
            return
        }
        guard connected != listeningOn else { return }
        do {
            try stream.start(deviceIdentifier: connected)
            listeningOn = connected
        } catch {
            note(error.localizedDescription)
        }
    }

    private func dropped(_ reason: String) {
        note(reason)
        drop?.yield()
    }

    /// Once per start of the app: the channel may drop often, for example when the glasses are folded
    private func note(_ reason: String) {
        print("[MetaLaunch] \(reason)")
        guard !noted else { return }
        noted = true
        onNote?(reason)
    }

    /// Meta AI waits for the answer and otherwise says that the app does not respond: answered first, done afterwards
    private func answer(_ invocation: any VoiceInvocation) async {
        guard let launch = invocation as? LaunchApp else { return }
        _ = await launch.responseHandle.sendSuccess(actionOutput: nil)
        onLaunch?()
    }
}

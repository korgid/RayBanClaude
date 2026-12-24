import CallKit

/// Tells whether a phone call is ringing or running (also calls of other apps that use the iPhone's call screen).
/// Only that – iOS gives no number and no name.
@MainActor
final class CallWatch: NSObject {
    private let observer = CXCallObserver()
    /// Something changed: a call rings, was answered, or is over. The parameter: a call has been answered
    var onChange: ((_ connected: Bool) -> Void)?

    override init() {
        super.init()
        observer.setDelegate(self, queue: .main)
    }

    var inProgress: Bool { observer.calls.contains { !$0.hasEnded } }
    var isConnected: Bool { observer.calls.contains { !$0.hasEnded && $0.hasConnected } }
}

extension CallWatch: CXCallObserverDelegate {
    nonisolated func callObserver(_ callObserver: CXCallObserver, callChanged call: CXCall) {
        let connected = call.hasConnected
        Task { @MainActor in self.onChange?(connected) }
    }
}

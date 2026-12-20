import Foundation
import Combine

enum FrameSourceType: String, CaseIterable, Identifiable {
    case iPhone = "iPhone camera"
    case rayBan = "Ray-Ban Meta"

    var id: String { rawValue }

    /// Full name for pickers and VoiceOver (the raw values stay English – they are only identifiers)
    var title: String {
        switch self {
        case .iPhone: return tr("iPhone camera", "아이폰 카메라")
        case .rayBan: return tr("Meta glasses", "Meta 안경")
        }
    }

    var shortLabel: String {
        switch self {
        case .iPhone: return tr("iPhone", "아이폰")
        case .rayBan: return tr("Glasses", "안경")
        }
    }

    var icon: String {
        switch self {
        case .iPhone: return "camera.fill"
        case .rayBan: return "eyeglasses"
        }
    }

    /// Value for the `source` field on the server
    var wireName: String {
        switch self {
        case .iPhone: return "iphone"
        case .rayBan: return "rayban"
        }
    }
}

@MainActor
protocol FrameSource: AnyObject {
    var latestFrame: Data? { get }
    var isRunning: Bool { get }
    var sourceType: FrameSourceType { get }
    var connectionStatus: FrameSourceStatus { get }
    func start() throws
    func stop()
    func consumeFrame() -> Data?
    /// A fresh, ideally sharp photo (briefly starts the camera if needed)
    func capturePhoto() async -> Data?
    /// Wake the camera early – e.g. as soon as “What is this …” is recognized
    func prepareCapture()
}

enum FrameSourceStatus: Equatable {
    case disconnected
    case connecting
    case connected
    /// Ready, camera off – only takes photos on demand (glasses)
    case standby
    case error(String)

    var label: String {
        switch self {
        case .disconnected: return tr("Disconnected", "연결 끊김")
        case .connecting: return tr("Connecting …", "연결 중…")
        case .connected: return tr("Connected", "연결됨")
        case .standby: return tr("Ready – camera only on demand", "준비됨 – 카메라는 필요할 때만")
        case .error(let msg): return msg
        }
    }

    /// Connected or ready for a photo
    var isReady: Bool {
        switch self {
        case .connected, .standby: return true
        default: return false
        }
    }

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

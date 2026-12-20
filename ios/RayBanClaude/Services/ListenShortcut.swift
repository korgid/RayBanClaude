import AppIntents

/// Hands a shortcut over to the running app. A shortcut can arrive before the app has finished
/// launching – then it is kept until the session is ready.
@MainActor
final class ShortcutBridge {
    static let shared = ShortcutBridge()
    private var handler: (() -> Void)?
    private var pending = false

    func attach(_ handler: @escaping () -> Void) {
        self.handler = handler
        guard pending else { return }
        pending = false
        handler()
    }

    func requestListening() {
        if let handler {
            handler()
        } else {
            pending = true
        }
    }

    /// Power save from a shortcut – only if the app is running (nothing to put to sleep otherwise)
    var sleepHandler: (() -> Void)?

    func requestSleep() {
        sleepHandler?()
    }
}

/// "듣기 시작": listen at once without the wake word. Appears in the Shortcuts app by itself, so it can be
/// put on the Action button or Back Tap, or started with Siri.
struct StartListeningIntent: AppIntent {
    static let title: LocalizedStringResource = "듣기 시작"
    static let description = IntentDescription("호출어 없이 바로 듣기 시작해요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.requestListening()
        return .result()
    }
}

/// "절전(끄기)": microphone and camera off until the app is woken again.
struct SleepIntent: AppIntent {
    static let title: LocalizedStringResource = "절전(끄기)"
    static let description = IntentDescription("마이크와 카메라를 끄고 쉬어요. “듣기 시작”이나 앱의 마이크 버튼으로 다시 깨워요.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.requestSleep()
        return .result()
    }
}

struct ClaudeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartListeningIntent(),
            phrases: [
                "\(.applicationName) 듣기 시작",
                "\(.applicationName) 듣기",
                "\(.applicationName) 불러 줘",
                "\(.applicationName) 들어 줘",
                "Start listening with \(.applicationName)",
            ],
            shortTitle: "듣기 시작",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: SleepIntent(),
            phrases: [
                "\(.applicationName) 끄기",
                "\(.applicationName) 절전",
            ],
            shortTitle: "절전(끄기)",
            systemImageName: "moon.fill"
        )
    }
}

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

    /// A question asked through Siri – answered by the running session, or without one
    var askHandler: ((String) async -> String)?

    private var repeats = MessageRepeats()

    func ask(_ asked: String) async -> String {
        // One message can start the automation twice: the second answer is empty, so that nothing is read out twice
        guard !repeats.isRepeat(asked) else { return "" }
        switch HeardMessage.of(asked, names: .current, asked: AskedBack.fresh()) {
        case .declined:
            AskedBack.clear()
            return tr("All right. Please say it once more.", "알겠어요. 다시 한번 말해 주세요.")
        case .confirm(let command):
            let line = tr("Did you say “\(command)”?", "“\(command)”\(CallNames.endsInConsonant(command) ? "이라고" : "라고") 하신 거예요?")
            AskedBack(heard: asked, question: line, command: command, at: Date()).save()
            return line
        case .text(let question):
            // A command is no reply, and what was asked back before is over
            if LockedRequest.of(question) != nil { AskedBack.clear() }
            let answer = if let askHandler { await askHandler(question) } else { await SiriAnswer.answerWithoutSession(question) }
            // Without an answer the same words said again are no repetition
            if SiriAnswer.failures.contains(answer) { repeats.forget() }
            return answer
        }
    }

    /// Nothing to do: running this already brought the app's process up
    func noteWarm() {
        print("[Shortcut] App kept ready in the background")
    }

    func requestListening() {
        if let handler {
            handler()
        } else {
            pending = true
        }
    }

    /// "사진분석": kept until the session is ready, like the listening
    var photoHandler: (() -> Void)? {
        didSet {
            guard photoPending, let photoHandler else { return }
            photoPending = false
            photoHandler()
        }
    }
    private var photoPending = false

    func requestLatestPhoto() {
        if let photoHandler {
            photoHandler()
        } else {
            photoPending = true
        }
    }

    /// "독서시작": kept until the session is ready, like the listening
    var readingHandler: (() -> Void)? {
        didSet {
            guard readingPending, let readingHandler else { return }
            readingPending = false
            readingHandler()
        }
    }
    private var readingPending = false

    func requestReading() {
        if let readingHandler {
            readingHandler()
        } else {
            readingPending = true
        }
    }

    /// Power save from a shortcut – only if the app is running (nothing to put to sleep otherwise)
    var sleepHandler: (() -> Void)?

    func requestSleep() {
        sleepHandler?()
    }
}

/// "민자 듣기" ("민자" is the user's name for this app since 2026-12-26, before "기능듣기"; the Claude app is "동구"): listen at once without the wake word. Appears in the Shortcuts app by itself, so it can be
/// put on the Action button or Back Tap, or started with Siri.
struct StartListeningIntent: AppIntent {
    static let title: LocalizedStringResource = "민자 듣기"
    static let description = IntentDescription("호출어 없이 바로 듣기 시작해요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.requestListening()
        return .result()
    }
}

/// "사진분석": this app looks at the latest photo of the iPhone and explains it aloud. It opens the app, so Siri wants the
/// iPhone unlocked first – nobody else can have the photos described. (The Claude app's own action of that name takes no
/// photo from a shortcut.)
struct ExplainLatestPhotoIntent: AppIntent {
    static let title: LocalizedStringResource = "사진분석"
    static let description = IntentDescription("아이폰에 있는 가장 최근 사진을 바로 설명해 줘요. 다른 동작을 이어 줄 필요가 없어요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.requestLatestPhoto()
        return .result()
    }
}

/// "독서시작": one tap on an icon on the Home Screen or Back Tap, and the reading begins. It opens the app, because iOS lets
/// no app start the sound and the glasses' camera reliably from behind.
struct StartReadingIntent: AppIntent {
    static let title: LocalizedStringResource = "독서시작"
    static let description = IntentDescription("앱을 열고 바로 독서를 시작해요. 읽는 방식은 설정에서 고른 대로예요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.requestReading()
        return .result()
    }
}

/// "질문하기": Siri asks for the question and speaks the answer. The app is not opened, so it works on a locked iPhone.
struct AskIntent: AppIntent {
    static let title: LocalizedStringResource = "질문하기"
    static let description = IntentDescription("아이폰이 잠겨 있어도 시리가 질문을 듣고 짧은 답을 읽어 줘요.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "질문", requestValueDialog: "무엇이 궁금하세요?")
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let answer = await ShortcutBridge.shared.ask(question)
        // The value is for shortcuts that go on with the answer, such as "텍스트 말하기" after a message automation
        return .result(value: answer, dialog: IntentDialog(stringLiteral: answer))
    }
}

/// "안경으로 듣기": move the app from the car or another Bluetooth device to the glasses and listen at once.
struct ListenOnGlassesIntent: AppIntent {
    static let title: LocalizedStringResource = "안경으로 듣기"
    static let description = IntentDescription("차나 다른 블루투스 기기에 연결돼 있어도 안경으로 듣고 말해요. 바로 듣기 시작해요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AudioSessionManager.shared.choose(.glasses)
        ShortcutBridge.shared.requestListening()
        return .result()
    }
}

/// "블루투스로 듣기": to the car, speaker or earphones. The type keeps its name, so shortcuts made with it go on working.
struct ListenOnCarIntent: AppIntent {
    static let title: LocalizedStringResource = "블루투스로 듣기"
    static let description = IntentDescription("차, 스피커 같은 다른 블루투스 기기로 듣고 말해요. 바로 듣기 시작해요.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AudioSessionManager.shared.choose(.other)
        ShortcutBridge.shared.requestListening()
        return .result()
    }
}

/// "미리 준비": starts the app in the background without showing it and without touching microphone, audio
/// or glasses. Put into an automation ("when the glasses connect"), the app is already in memory when it is
/// called – Back Tap then answers without the launch delay.
struct PrepareIntent: AppIntent {
    static let title: LocalizedStringResource = "미리 준비"
    static let description = IntentDescription("앱을 화면에 띄우지 않고 미리 켜 둬요. 마이크와 안경은 건드리지 않아요.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        ShortcutBridge.shared.noteWarm()
        return .result()
    }
}

/// "절전(끄기)": microphone and camera off until the app is woken again.
struct SleepIntent: AppIntent {
    static let title: LocalizedStringResource = "절전(끄기)"
    static let description = IntentDescription("마이크와 카메라를 끄고 쉬어요. 앱을 다시 부르거나 앱의 마이크 버튼을 누르면 깨어나요.")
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
                // Fixed when the app is built: Siri does not learn a name from the settings. Not the name alone: the user has a shortcut "민자", and Siri must not have to choose between two
                "\(.applicationName)야",
                "\(.applicationName) 듣기 시작",
                "\(.applicationName) 듣기",
                "\(.applicationName)듣기", // with the Siri name "기능": "기능듣기"
                "\(.applicationName) 불러 줘",
                "\(.applicationName) 들어 줘",
                "Start listening with \(.applicationName)",
            ],
            shortTitle: "민자 듣기",
            systemImageName: "mic.fill"
        )
        AppShortcut(
            intent: ExplainLatestPhotoIntent(),
            phrases: [
                "\(.applicationName) 사진분석",
                "\(.applicationName) 사진 분석",
                "\(.applicationName) 최근 사진 분석",
                "Explain the latest photo with \(.applicationName)",
            ],
            shortTitle: "사진분석",
            systemImageName: "photo"
        )
        AppShortcut(
            intent: StartReadingIntent(),
            phrases: [
                "\(.applicationName) 독서시작",
                "\(.applicationName) 독서 시작",
                "Start reading with \(.applicationName)",
            ],
            shortTitle: "독서시작",
            systemImageName: "book"
        )
        AppShortcut(
            intent: AskIntent(),
            phrases: [
                "\(.applicationName) 질문",
                "\(.applicationName) 질문할게",
                "\(.applicationName)에게 질문",
                "Question for \(.applicationName)",
            ],
            shortTitle: "질문하기",
            systemImageName: "questionmark.bubble"
        )
        AppShortcut(
            intent: ListenOnGlassesIntent(),
            phrases: [
                "\(.applicationName) 안경으로 듣기",
                "\(.applicationName) 안경으로 들을게",
            ],
            shortTitle: "안경으로 듣기",
            systemImageName: "eyeglasses"
        )
        AppShortcut(
            intent: ListenOnCarIntent(),
            phrases: [
                "\(.applicationName) 블루투스로 듣기",
                "\(.applicationName) 차로 듣기",
                "\(.applicationName) 차로 들을게",
            ],
            shortTitle: "블루투스로 듣기",
            systemImageName: "hifispeaker"
        )
        AppShortcut(
            intent: PrepareIntent(),
            phrases: [
                "\(.applicationName) 미리 준비",
                "\(.applicationName) 준비",
            ],
            shortTitle: "미리 준비",
            systemImageName: "bolt.fill"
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

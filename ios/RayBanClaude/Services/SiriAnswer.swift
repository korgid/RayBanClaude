import Foundation

/// One question, one answer, spoken by Siri: works while the iPhone is locked, because no app has to be opened and the
/// app does not need the microphone (Siri listens and speaks). Anyone holding the locked iPhone could ask – so nothing
/// personal is within reach here: no memory, no addresses, no calendar, no notebooks, no phone actions.
@MainActor
enum SiriAnswer {
    /// iOS ends an intent that takes too long without a word – better to say so in time
    private static let timeLimit: UInt64 = 22_000_000_000
    private static let maxTokens = 700

    private static let instructions = """
    You are Claude, asked through Siri while the user's iPhone may be locked. Your answer is spoken aloud.
    - Answer in the language of the question - usually Korean, natural polite 해요체, every sentence ending in ~요 and never in ~니다 - in 1-3 short sentences, without \
    Markdown, lists, links or emojis.
    - Weather, prices, news and other current facts: use web_search once, with exact words including the year and month, and name the time and source briefly. Asked for a recommendation, pick one or two and say why; never read out a list that does not answer the question. If the \
    question needs a place and names none, ask which place.
    - The question was written down from speech, often by a dictation that mishears Korean, so words may be wrong or cut in the \
    wrong place. Read it aloud in your mind: what sounds like it and makes sense is what was meant. Clear enough: answer that, and \
    let the answer name the word as you understood it. Two meanings equally likely, or none that makes sense: never make an answer \
    up, only ask back in one short sentence that names your best guess and ends with a question mark, for example \
    "산업안전보건법 제18조라고 물으신 거예요?". The reply comes with the next message. Do not search before asking back.
    - Ask back only for these two reasons. Otherwise never end with a question or an offer.
    - Korean law: name the act, and the article only when you are sure of it.
    - You have no access to the user's calendar, notes, addresses, photos, glasses or phone functions here. \
    If the question needs one of them, say in one sentence that the iPhone has to be unlocked for that.
    """

    private static var late: String { tr("That took too long. Please ask again.", "답이 늦어지고 있어요. 다시 한번 물어봐 주세요.") }
    private static var failed: String { tr("I could not get an answer. Please check the connection.", "답을 받지 못했어요. 인터넷 연결을 확인해 주세요.") }
    /// Instead of an answer
    static var failures: [String] { [late, failed] }

    static var sleeping: String { tr("Resting now. Call me again and I am back.", "절전으로 쉴게요. 다시 부르면 바로 깨어나요.") }

    /// Functions said to Siri. Another app or the microphone cannot be opened from here, locked or not: such a request
    /// is kept, and done as soon as the user has unlocked the iPhone and this app is in front.
    private static func functionAnswer(_ text: String) -> String? {
        if let place = ListeningPlanner.command(in: text) {
            switch AudioSessionManager.shared.choose(place) {
            case .glassesMissing: return tr("The glasses are not connected.", "안경이 연결되어 있지 않아 바꾸지 못했어요.")
            case .otherMissing: return tr("No other Bluetooth device is connected.", "다른 블루투스 기기가 연결되어 있지 않아 바꾸지 못했어요.")
            default: return place == .glasses ? tr("From now on on the glasses.", "이제 안경으로 들려 드릴게요.") : tr("From now on on the other device.", "이제 다른 블루투스 기기로 들려 드릴게요.")
            }
        }
        switch LockedRequest.of(text) {
        case nil: return nil
        case .later:
            WaitingRequest(text: text, askedAt: Date()).save()
            AppNotices.waiting(for: text)
            return tr("Unlock the iPhone and tap the notification, and it starts at once.", "잠금을 풀고 알림을 한 번 누르면 바로 시작할게요.")
        case .sleep: return sleeping
        case .stopReading: return tr("No reading is running.", "진행 중인 독서가 없어요.")
        case .stopWalk: return tr("No story is being told.", "들려드리고 있는 이야기가 없어요.")
        case .stopMeeting: return tr("No meeting is being listened to.", "진행 중인 회의듣기가 없어요.")
        case .endClaude: return tr("Say “end” to Claude itself.", "클로드 대화에 대고 종료라고 말하면 꺼져요.")
        }
    }

    static func answer(_ question: String, config: ClaudeConfig, tracker: CostTracker, client: DirectClaudeClient) async -> String {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return tr("I did not catch a question.", "질문을 듣지 못했어요.") }
        if let done = functionAnswer(question) {
            AskedBack.clear()
            return done
        }
        guard !tracker.isOverBudget(config.monthlyBudgetUSD) else {
            return tr("This month's API limit is reached. Unlock the iPhone to decide about it.", "이번 달 API 한도에 닿았어요. 잠금을 풀고 앱에서 정해 주세요.")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEE, MMMM d, yyyy, HH:mm"
        // Stays kept when no answer comes, so that the reply can be said once more
        let before = AskedBack.fresh()
        let asked = "(Local time: \(formatter.string(from: Date())))\n\(before?.context(for: question) ?? question)"
        let (late, failed) = (Self.late, Self.failed)
        return await withTaskGroup(of: String.self) { group in
            group.addTask { @MainActor in
                let text = try? await client.complete(system: instructions, user: asked, model: config.directModel,
                                                      apiKey: config.anthropicAPIKey, maxTokens: maxTokens, webSearch: config.webSearchEnabled)
                guard let text, !text.isEmpty else { return failed }
                let answer = PoliteStyle.polite(text)
                // Too late: the user has heard that it took too long, and knows of no question
                guard !Task.isCancelled else { return late }
                AskedBack.clear()
                AskedBack.from(heard: question, answer: answer, at: Date())?.save()
                return answer
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeLimit)
                return late
            }
            let first = await group.next() ?? failed
            group.cancelAll()
            return first
        }
    }

    /// The app was started only for this question, its session does not exist
    static func answerWithoutSession(_ question: String) async -> String {
        let config = ClaudeConfig.peek()
        AppText.korean = config.speechLanguage.hasPrefix("ko")
        // Also the case after a restart, before the iPhone was unlocked once: nothing is readable then, and nothing is written
        guard config.hasDirectKey else {
            return tr("Unlock the iPhone once and check the API key in the app.", "아이폰 잠금을 한 번 풀고, 앱에 API 키가 있는지 확인해 주세요.")
        }
        let tracker = CostTracker()
        let client = DirectClaudeClient()
        client.korean = AppText.korean
        // Announced only once: without a session this answer is the only place where it can be heard
        var alert: CostTracker.Alert?
        client.onUsage = { response, model in
            alert = tracker.record(response: response, requestedModel: model, budgetUSD: config.monthlyBudgetUSD) ?? alert
        }
        let text = await answer(question, config: config, tracker: tracker, client: client)
        guard let alert else { return text }
        return text + tr(" This month's API costs have passed \(alert.usd) dollars.", " 이번 달 API 요금이 \(alert.usd)달러를 넘었어요.")
    }
}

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
    - Answer in the language of the question - usually Korean, natural polite 해요체 - in 1-3 short sentences, without \
    Markdown, lists, links or emojis.
    - Weather, prices, news and other current facts: use web_search once and name the time and source briefly. If the \
    question needs a place and names none, say that the place has to be named in the question.
    - Korean law: name the act, and the article only when you are sure of it.
    - You have no access to the user's calendar, notes, addresses, photos, glasses or phone functions here, and you cannot \
    ask back. If the question needs one of them, say in one sentence that the iPhone has to be unlocked for that.
    """

    static func answer(_ question: String, config: ClaudeConfig, tracker: CostTracker, client: DirectClaudeClient) async -> String {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return tr("I did not catch a question.", "질문을 듣지 못했어요.") }
        guard !tracker.isOverBudget(config.monthlyBudgetUSD) else {
            return tr("This month's API limit is reached. Unlock the iPhone to decide about it.", "이번 달 API 한도에 닿았어요. 잠금을 풀고 앱에서 정해 주세요.")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "EEEE, MMMM d, yyyy, HH:mm"
        let asked = "(Local time: \(formatter.string(from: Date())))\n\(question)"
        let late = tr("That took too long. Please ask again.", "답이 늦어지고 있어요. 다시 한번 물어봐 주세요.")
        let failed = tr("I could not get an answer. Please check the connection.", "답을 받지 못했어요. 인터넷 연결을 확인해 주세요.")
        return await withTaskGroup(of: String.self) { group in
            group.addTask { @MainActor in
                let text = try? await client.complete(system: instructions, user: asked, model: config.directModel,
                                                      apiKey: config.anthropicAPIKey, maxTokens: maxTokens, webSearch: config.webSearchEnabled)
                guard let text, !text.isEmpty else { return failed }
                return text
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
        client.onUsage = { response, model in
            _ = tracker.record(response: response, requestedModel: model, budgetUSD: config.monthlyBudgetUSD)
        }
        return await answer(question, config: config, tracker: tracker, client: client)
    }
}

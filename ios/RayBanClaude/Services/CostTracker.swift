import Foundation

/// Cost guard for direct mode: adds up what every API answer cost (from its `usage` block),
/// per day and per month, and warns when the monthly budget is nearly or fully used.
/// Everything stays on this iPhone.
@MainActor
final class CostTracker: ObservableObject {
    /// USD per million tokens (platform.claude.com/docs/en/about-claude/pricing, as of 2026-12)
    private struct Price {
        let input: Double
        let cacheWrite: Double
        let cacheRead: Double
        let output: Double
    }

    private static let prices: [(prefix: String, price: Price)] = [
        // Fable 5.2: $8 in / $40 out; cache write = 1.25 × input (5-minute cache)
        ("claude-fable", Price(input: 8, cacheWrite: 10, cacheRead: 0.20, output: 40)),
        ("claude-opus", Price(input: 4, cacheWrite: 5, cacheRead: 0.20, output: 20)),
        ("claude-sonnet", Price(input: 2, cacheWrite: 2.5, cacheRead: 0.10, output: 10)),
        ("claude-haiku", Price(input: 0.10, cacheWrite: 0.125, cacheRead: 0.01, output: 0.50)),
    ]
    private static let webSearchUSD = 10.0 / 1000
    private static let tokensPerUnit = 1_000_000.0
    /// Announcements start at this amount (USD) …
    private static let firstAlertUSD = 10
    /// … and repeat every time this many dollars more are used
    private static let alertStepUSD = 5
    /// Monthly limit at the start of every month (USD)
    nonisolated static let baseLimitUSD = 50.0
    /// The user may raise the limit by this much at a time, by saying yes when asked …
    nonisolated static let limitStepUSD = 10.0
    /// … but never beyond this amount
    nonisolated static let hardLimitUSD = 80.0
    nonisolated static let cheapestModel = "claude-haiku-5-5"
    private static let storageKey = "RayBanClaudeCosts"

    /// The amount that was just reached, rounded down to the 5-dollar step (10, 15, 20 …)
    struct Alert {
        let usd: Int
    }

    private struct Stored: Codable {
        var month = ""
        var monthUSD = 0.0
        var day = ""
        var dayUSD = 0.0
        var monthAnswers = 0
        /// Highest step (USD) already announced this month; 0 = none yet.
        /// The name is from the earlier percent steps – kept so that stored totals still load.
        var warnedPercent = 0
    }

    @Published private(set) var monthUSD = 0.0
    @Published private(set) var dayUSD = 0.0
    @Published private(set) var monthAnswers = 0
    private var stored = Stored()
    private let persistent: Bool

    init(persistent: Bool = true) {
        self.persistent = persistent
        if persistent, let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(Stored.self, from: data) {
            stored = saved
        }
        rollOver()
    }

    /// Adds one API response. Returns an alert the first time a budget threshold is crossed this month.
    func record(response: [String: Any], requestedModel: String, budgetUSD: Double) -> Alert? {
        guard let usage = response["usage"] as? [String: Any] else { return nil }
        rollOver()
        let cost = Self.cost(usage: usage, model: response["model"] as? String ?? requestedModel)
        stored.monthUSD += cost
        stored.dayUSD += cost
        stored.monthAnswers += 1

        var alert: Alert?
        // Several steps crossed by one answer → only the highest is announced
        let step = Self.alertStep(forUSD: stored.monthUSD)
        if step >= Self.firstAlertUSD, step > stored.warnedPercent {
            stored.warnedPercent = step
            alert = Alert(usd: step)
        }
        save()
        return alert
    }

    /// The 5-dollar step an amount has reached: 9.99 → 5, 10.0 → 10, 14.2 → 10, 15.0 → 15
    static func alertStep(forUSD amount: Double) -> Int {
        Int(amount) / alertStepUSD * alertStepUSD
    }

    /// Current month as "yyyy-MM" (the limit goes back to its base value in a new month)
    static func currentMonth() -> String { monthFormatter.string(from: Date()) }

    func isOverBudget(_ budgetUSD: Double) -> Bool {
        rollOver()
        return budgetUSD > 0 && stored.monthUSD >= budgetUSD
    }

    func resetMonth() {
        stored = Stored()
        rollOver()
    }

    /// One spoken-friendly line: today, this month, share of the budget
    func summary(korean: Bool, budgetUSD: Double) -> String {
        rollOver()
        let today = Self.usd(stored.dayUSD)
        let month = Self.usd(stored.monthUSD)
        guard budgetUSD > 0 else {
            return korean ? "오늘 \(today), 이번 달 \(month) 사용했어요." : "Today \(today), this month \(month)."
        }
        let share = Int((stored.monthUSD / budgetUSD * 100).rounded())
        return korean
            ? "오늘 \(today), 이번 달 \(month) 사용했어요. 월 예산 \(Self.usd(budgetUSD))의 \(share)%예요."
            : "Today \(today), this month \(month) – \(share)% of the \(Self.usd(budgetUSD)) monthly budget."
    }

    static func usd(_ value: Double) -> String {
        String(format: value < 10 ? "$%.2f" : "$%.1f", value)
    }

    private static func cost(usage: [String: Any], model: String) -> Double {
        let price = prices.first { model.hasPrefix($0.prefix) }?.price ?? prices[0].price // unknown → most expensive (Fable)
        func tokens(_ key: String) -> Double { (usage[key] as? NSNumber)?.doubleValue ?? 0 }
        let tokenCost = (tokens("input_tokens") * price.input
            + tokens("cache_creation_input_tokens") * price.cacheWrite
            + tokens("cache_read_input_tokens") * price.cacheRead
            + tokens("output_tokens") * price.output) / tokensPerUnit
        let searches = ((usage["server_tool_use"] as? [String: Any])?["web_search_requests"] as? NSNumber)?.doubleValue ?? 0
        return tokenCost + searches * webSearchUSD
    }

    /// New day / new month → start counting again
    private func rollOver() {
        let now = Date()
        let month = Self.monthFormatter.string(from: now)
        let day = Self.dayFormatter.string(from: now)
        if stored.month != month {
            stored = Stored(month: month, day: day)
            save()
        } else if stored.day != day {
            stored.day = day
            stored.dayUSD = 0
            save()
        }
        publish()
    }

    private func save() {
        if persistent, let data = try? JSONEncoder().encode(stored) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
        publish()
    }

    private func publish() {
        if monthUSD != stored.monthUSD { monthUSD = stored.monthUSD }
        if dayUSD != stored.dayUSD { dayUSD = stored.dayUSD }
        if monthAnswers != stored.monthAnswers { monthAnswers = stored.monthAnswers }
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f
    }

    private static let monthFormatter = formatter("yyyy-MM")
    private static let dayFormatter = formatter("yyyy-MM-dd")
}

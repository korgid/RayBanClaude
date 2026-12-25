import Foundation

/// The latest photo of the iPhone, explained by the Claude app: the user's shortcut fetches it and gives it to Claude's
/// action "Analyze Photo". Judgement only, checked before every build (ios/Checks/PhotoHandoff).
///
/// Whether that action gives its answer back as text is documented nowhere. So the shortcut reports back here either way:
/// with text, this app reads it aloud; without, this app looks at the photo itself. The user always hears an answer.
struct PhotoHandoff {
    static let defaultShortcut = "사진분석"

    // MARK: - What the user said

    /// The shortcut's own name, said to this app
    private static let bareCommands: Set<String> = ["사진분석", "사진분석해", "사진분석해줘", "사진분석해줘요", "사진분석해주세요", "사진분석시작"]
    private static let latestWords = ["최근사진", "최근찍은", "최근에찍은", "마지막사진", "마지막으로찍은", "마지막에찍은", "찍어둔사진", "찍어놓은사진", "latestphoto", "lastphoto"]
    /// Words that ask for nothing but an explanation of the whole picture
    private static let generalWords = ["사진첩에서", "사진첩의", "사진첩", "가장", "제일", "사진을", "사진", "한장", "하나", "클로드로", "클로드에서", "클로드한테", "클로드앱에서", "클로드앱으로",
                                       "분석을", "분석해", "분석", "설명해", "설명", "봐", "보고", "보여", "보내서", "보내", "알려", "뭐야", "뭔지", "이게", "이거",
                                       "주세요", "줄래", "줘요", "줘", "좀", "the", "my", "please", "analyze", "analyse", "explain", "describe"]

    private static func compact(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// "최근 찍은 사진 분석해 줘", "사진분석" – a picture that is already on the iPhone is meant
    static func asksForLatest(_ text: String) -> Bool {
        let words = compact(text)
        return bareCommands.contains(words) || latestWords.contains { words.contains($0) }
    }

    /// Only a plain request goes to the shortcut. It takes no question along, so "최근 사진에서 유통기한이 언제야?" is
    /// answered by this app.
    static func isPlainRequest(_ text: String) -> Bool {
        var rest = compact(text)
        if bareCommands.contains(rest) { return true }
        guard let latest = latestWords.first(where: { rest.contains($0) }) else { return false }
        rest = rest.replacingOccurrences(of: latest, with: " ")
        // Longest first, so that "분석해" does not leave "해" behind
        generalWords.sorted { $0.count > $1.count }.forEach { rest = rest.replacingOccurrences(of: $0, with: " ") }
        return rest.allSatisfy(\.isWhitespace)
    }

    // MARK: - There and back

    enum Outcome: Equatable {
        case answer(String)
        /// It ran, but no text came back
        case nothing
        /// Missing or broken
        case error
    }

    private static let scheme = "raybanclaude"
    static let doneHost = "photo-answer"
    static let failedHost = "photo-failed"
    /// A longer wait means that the user has moved on
    static let window: TimeInterval = 180
    private static let maxAnswerLetters = 4_000

    let startedAt: Date
    let question: String
    /// Only the answer to this very request counts: any page could open a link into this app
    let token: String

    init(question: String, startedAt: Date = Date(), token: String = UUID().uuidString) {
        self.question = question
        self.startedAt = startedAt
        self.token = token
    }

    func shortcutURL(name: String) -> URL? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let encoded = Self.encode(name),
              let done = Self.encode("\(Self.scheme)://\(Self.doneHost)?token=\(token)"),
              let failed = Self.encode("\(Self.scheme)://\(Self.failedHost)?token=\(token)") else { return nil }
        return URL(string: "shortcuts://x-callback-url/run-shortcut?name=\(encoded)&x-success=\(done)&x-cancel=\(done)&x-error=\(failed)")
    }

    private static func encode(_ text: String) -> String? {
        // ASCII letters and digits only: `alphanumerics` would let Hangul through
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return text.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    static func isReturn(_ url: URL) -> Bool { url.scheme == scheme && (url.host == doneHost || url.host == failedHost) }

    /// nil = not the answer to this request
    func outcome(of url: URL, now: Date = Date()) -> Outcome? {
        let age = now.timeIntervalSince(startedAt)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard Self.isReturn(url), age >= 0, age <= Self.window, items.first(where: { $0.name == "token" })?.value == token else { return nil }
        guard url.host == Self.doneHost else { return .error }
        let text = Self.spoken(items.first { $0.name == "result" }?.value ?? "")
        return text.isEmpty ? .nothing : .answer(text)
    }

    /// Without Markdown signs, and nothing that is only a file name ("IMG_0412.HEIC": the photo itself came back, no answer)
    private static func spoken(_ result: String) -> String {
        let plain = result.replacingOccurrences(of: "[*#`_]{1,}", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let isFileName = plain.range(of: "^[^\\n]{1,80}\\.(heic|heif|jpe?g|png|webp)$", options: [.regularExpression, .caseInsensitive]) != nil
        return isFileName || !plain.contains(where: \.isLetter) ? "" : String(plain.prefix(maxAnswerLetters))
    }
}

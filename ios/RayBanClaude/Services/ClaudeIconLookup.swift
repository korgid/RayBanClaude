import Foundation

/// Where the Claude app's icon comes from: Apple's public App Store lookup. The icon is a trademark and this repository is
/// public, so the picture is never part of the app – each iPhone fetches it once and keeps it.
enum ClaudeIconLookup {
    /// "Claude by Anthropic" in the App Store (apps.apple.com/app/id6473753684)
    static let appId = 6_473_753_684
    static let lookupURL = URL(string: "https://itunes.apple.com/lookup?id=\(appId)&country=kr")

    private static let seller = "anthropic"
    private static let pictureHost = ".mzstatic.com"
    /// Newer icon after an update of the Claude app: looked up again once a month
    private static let lifetime: TimeInterval = 30 * 24 * 60 * 60
    static let maxPictureBytes = 2_000_000

    private struct Answer: Decodable {
        struct App: Decodable {
            let trackId: Int?
            let sellerName: String?
            let artistName: String?
            let artworkUrl512: String?
            let artworkUrl100: String?
        }
        let results: [App]
    }

    /// The picture's address in Apple's answer; nil unless it is Anthropic's app and Apple's own picture server
    static func pictureURL(in data: Data) -> URL? {
        guard let app = (try? JSONDecoder().decode(Answer.self, from: data))?.results.first(where: { $0.trackId == appId }),
              [app.sellerName, app.artistName].contains(where: { $0?.lowercased().contains(seller) == true }),
              let url = (app.artworkUrl512 ?? app.artworkUrl100).flatMap(URL.init(string:)),
              url.scheme == "https", url.host?.hasSuffix(pictureHost) == true else { return nil }
        return url
    }

    /// Nothing kept yet, or kept for longer than a month
    static func isDue(savedAt: Date?, now: Date = Date()) -> Bool {
        guard let savedAt else { return true }
        return now.timeIntervalSince(savedAt) > lifetime
    }
}

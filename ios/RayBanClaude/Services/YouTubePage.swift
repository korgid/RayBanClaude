import Foundation

/// Reads the videos of a playlist out of YouTube's own playlist page. The public feed names 15 videos at most, the page
/// about 100. Kept apart from the app so that the build can check it (ios/Checks/YouTube).
enum YouTubePage {
    /// `app=desktop` keeps YouTube from sending an iPhone to the mobile page, which is built differently
    static func url(listId: String) -> URL? {
        var page = URLComponents(string: "https://www.youtube.com/playlist")
        page?.queryItems = [URLQueryItem(name: "list", value: listId), URLQueryItem(name: "app", value: "desktop")]
        return page?.url
    }

    /// Only links that belong to this playlist count, e.g. `/watch?v=ekr2nIex040\u0026list=PLMC9KNkIncKtPzgY-5rmhvj7fax8fdxoj`
    /// (the page writes "&" as `\u0026`); proposals next to it are left out. In the page's order, each video once.
    static func videoIds(in html: String, listId: String) -> [String] {
        let pattern = "watch\\?v=([A-Za-z0-9_-]{11})(?:&|&amp;|\\\\u0026)list=" + NSRegularExpression.escapedPattern(for: listId) + "(?![A-Za-z0-9_-])"
        guard let links = try? NSRegularExpression(pattern: pattern) else { return [] }
        var seen = Set<String>()
        return links.matches(in: html, range: NSRange(html.startIndex..., in: html))
            .compactMap { Range($0.range(at: 1), in: html).map { String(html[$0]) } }
            .filter { seen.insert($0).inserted }
    }
}

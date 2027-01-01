import Foundation

/// The user's YouTube playlists by name, so "좋아하는 연주곡 틀어 줘" can start one by voice.
/// Registered once in Settings (name + share link); stored on this iPhone only.
@MainActor
final class YouTubePlaylists: ObservableObject {
    struct Item: Identifiable, Codable, Equatable {
        let id: UUID
        var name: String
        /// The playlist id from the link (the value of `list=`)
        var listId: String
    }

    static let shared = YouTubePlaylists()

    @Published private(set) var items: [Item] = []

    private static let storageKey = "RayBanClaudeYouTubePlaylists"
    static let maxItems = 30
    private static let maxNameLength = 40
    private static let loadTimeout: TimeInterval = 6
    /// Playlist ids are letters, digits, "-" and "_" (e.g. PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf)
    private static let idCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
    private static let minIdLength = 10
    private static let maxIdLength = 80

    private init() {
        guard !DemoMode.isActive else {
            items = [Item(id: UUID(), name: "좋아하는 연주곡", listId: "PLdemo0000")]
            return
        }
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode([Item].self, from: data) else { return }
        items = saved
    }

    var names: [String] { items.map(\.name) }

    enum Problem { case name, full, link }

    /// Adds a playlist from its share link. nil = added
    func add(name: String, link: String) -> Problem? {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNameLength))
        // A name without a letter ("🎵") could neither be said nor told apart from the others
        guard !Self.key(clean).isEmpty else { return .name }
        guard let listId = Self.listId(in: link) else { return .link }
        guard items.count < Self.maxItems || items.contains(where: { Self.key($0.name) == Self.key(clean) }) else { return .full }
        items.removeAll { Self.key($0.name) == Self.key(clean) }
        items.append(Item(id: UUID(), name: clean, listId: listId))
        persist()
        return nil
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        persist()
    }

    /// The playlist the user most likely means: the same name, then one name containing the other
    func match(_ spoken: String) -> Item? {
        let wanted = Self.key(spoken)
        guard !wanted.isEmpty else { return nil }
        if let same = items.first(where: { Self.key($0.name) == wanted }) { return same }
        // Several that fit: which one is asked, not guessed
        let part = items.filter { !Self.key($0.name).isEmpty && (Self.key($0.name).contains(wanted) || wanted.contains(Self.key($0.name))) }
        return part.count == 1 ? part[0] : nil
    }

    /// "https://youtube.com/playlist?list=PL…&si=…" or a video link with "&list=PL…" → "PL…"; a bare id is taken as is
    static func listId(in link: String) -> String? {
        // Shared text often has a title in front: "내 노래 https://youtube.com/playlist?list=PL…"
        let words = link.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        let text = words.first { $0.contains("list=") } ?? words.joined(separator: " ")
        let fromLink = URLComponents(string: text)?.queryItems?.first { $0.name == "list" }?.value
        let candidate = fromLink ?? text
        let valid = (minIdLength...maxIdLength).contains(candidate.count)
            && candidate.unicodeScalars.allSatisfy(idCharacters.contains)
        return valid ? candidate : nil
    }

    /// The videos of a playlist: from its page (about the first 100), or, if that says nothing, from the public feed
    /// (15 at most). Empty for a private playlist.
    func videoIds(of item: Item) async -> [String] {
        async let page = Self.load(YouTubePage.url(listId: item.listId))
        async let feed = Self.load(Self.feedURL(listId: item.listId))
        let fromPage = YouTubePage.videoIds(in: await page ?? "", listId: item.listId)
        guard fromPage.isEmpty else { return fromPage }
        // Each entry carries <yt:videoId>dQw4w9WgXcQ</yt:videoId>
        return (await feed ?? "").components(separatedBy: "<yt:videoId>").dropFirst()
            .compactMap { $0.components(separatedBy: "</yt:videoId>").first }
            .filter { !$0.isEmpty && $0.unicodeScalars.allSatisfy(Self.idCharacters.contains) }
    }

    private static func feedURL(listId: String) -> URL? {
        var feed = URLComponents(string: "https://www.youtube.com/feeds/videos.xml")
        feed?.queryItems = [URLQueryItem(name: "playlist_id", value: listId)]
        return feed?.url
    }

    private static func load(_ url: URL?) async -> String? {
        guard let url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = loadTimeout
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func key(_ text: String) -> String {
        MemoryStore.normalized(text).filter { $0.isLetter || $0.isNumber }
    }

    private func persist() {
        guard !DemoMode.isActive, let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}

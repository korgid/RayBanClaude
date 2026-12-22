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
    private static let feedTimeout: TimeInterval = 6
    /// Playlist ids are letters, digits, "-" and "_" (e.g. PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf)
    private static let idCharacters = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
    private static let minIdLength = 10
    private static let maxIdLength = 80

    private init() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode([Item].self, from: data) else { return }
        items = saved
    }

    var names: [String] { items.map(\.name) }

    /// Adds a playlist from its share link. Returns false if the link carries no playlist id.
    @discardableResult
    func add(name: String, link: String) -> Bool {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNameLength))
        guard !clean.isEmpty, items.count < Self.maxItems, let listId = Self.listId(in: link) else { return false }
        items.removeAll { Self.key($0.name) == Self.key(clean) }
        items.append(Item(id: UUID(), name: clean, listId: listId))
        persist()
        return true
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        persist()
    }

    /// The playlist the user most likely means: the same name, then one name containing the other
    func match(_ spoken: String) -> Item? {
        let wanted = Self.key(spoken)
        guard !wanted.isEmpty else { return nil }
        return items.first { Self.key($0.name) == wanted }
            ?? items.first { Self.key($0.name).contains(wanted) || wanted.contains(Self.key($0.name)) }
    }

    /// "https://youtube.com/playlist?list=PL…&si=…" or a video link with "&list=PL…" → "PL…"; a bare id is taken as is
    static func listId(in link: String) -> String? {
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let fromLink = URLComponents(string: text)?.queryItems?.first { $0.name == "list" }?.value
        let candidate = fromLink ?? text
        let valid = (minIdLength...maxIdLength).contains(candidate.count)
            && candidate.unicodeScalars.allSatisfy(idCharacters.contains)
        return valid ? candidate : nil
    }

    /// The videos YouTube lists for a playlist in its public feed (first entries only; empty for a private playlist)
    func videoIds(of item: Item) async -> [String] {
        var feed = URLComponents(string: "https://www.youtube.com/feeds/videos.xml")
        feed?.queryItems = [URLQueryItem(name: "playlist_id", value: item.listId)]
        guard let url = feed?.url else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = Self.feedTimeout
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let xml = String(data: data, encoding: .utf8) else { return [] }
        // Each entry carries <yt:videoId>dQw4w9WgXcQ</yt:videoId>
        return xml.components(separatedBy: "<yt:videoId>").dropFirst()
            .compactMap { $0.components(separatedBy: "</yt:videoId>").first }
            .filter { !$0.isEmpty && $0.unicodeScalars.allSatisfy(Self.idCharacters.contains) }
    }

    private static func key(_ text: String) -> String {
        MemoryStore.normalized(text).filter { !$0.isWhitespace }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}

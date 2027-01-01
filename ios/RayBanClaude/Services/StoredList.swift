import Foundation

/// Reads the app's own lists (meeting records, notes, memory) so that one entry that cannot be read does not cost all the
/// others: the readable ones are used, and the file as it was is kept beside it before anything is written over it.
enum StoredList {
    private struct Lenient<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    static func read<Value: Decodable>(_ type: Value.Type, at url: URL) -> [Value] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        if let all = try? JSONDecoder().decode([Value].self, from: data) { return all }
        keepAside(url)
        return ((try? JSONDecoder().decode([Lenient<Value>].self, from: data)) ?? []).compactMap(\.value)
    }

    static func aside(_ url: URL) -> URL { url.deletingPathExtension().appendingPathExtension("unreadable.json") }

    /// A copy under another name; an older copy gives way
    static func keepAside(_ url: URL) {
        try? FileManager.default.removeItem(at: aside(url))
        try? FileManager.default.copyItem(at: url, to: aside(url))
    }
}

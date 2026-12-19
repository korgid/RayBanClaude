import Foundation

/// Notebooks that Claude writes into on request and reads back later – the base for the daily diary,
/// interest tracking, the study companion, word collection and field inspection records.
/// Text only, stored only on this iPhone in a protected file.
@MainActor
final class NotebookStore: ObservableObject {
    enum Book: String, Codable, CaseIterable, Identifiable {
        case diary, interests, study, words, inspection

        var id: String { rawValue }

        func title(korean: Bool) -> String {
            switch self {
            case .diary: return korean ? "하루 일기" : "Diary"
            case .interests: return korean ? "관심사" : "Interests"
            case .study: return korean ? "학습" : "Study"
            case .words: return korean ? "단어장" : "Words"
            case .inspection: return korean ? "현장 점검" : "Inspection"
            }
        }
    }

    struct Entry: Identifiable, Codable, Equatable {
        let id: UUID
        let book: Book
        var text: String
        let created: Date
    }

    @Published private(set) var entries: [Entry] = []

    static let maxEntries = 3000
    static let maxChars = 1500
    /// What Claude gets back from one read at most
    private static let readMaxEntries = 80
    private static let readMaxChars = 8000

    private let fileURL: URL?

    init(persistent: Bool = true) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        fileURL = persistent ? folder?.appendingPathComponent("notebooks.json") : nil
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    func entries(in book: Book) -> [Entry] { entries.filter { $0.book == book } }

    // MARK: - Modifying

    @discardableResult
    func add(_ raw: String, to book: Book) -> Entry? {
        let text = Self.clean(raw)
        guard !text.isEmpty else { return nil }
        let entry = Entry(id: UUID(), book: book, text: text, created: Date())
        entries.append(entry)
        if entries.count > Self.maxEntries { entries.removeFirst(entries.count - Self.maxEntries) }
        save()
        return entry
    }

    /// Delete the entries of a book that contain the words. Returns how many were deleted.
    @discardableResult
    func remove(matching query: String, in book: Book) -> Int {
        let needle = MemoryStore.normalized(Self.clean(query))
        guard !needle.isEmpty else { return 0 }
        let before = entries.count
        entries.removeAll { $0.book == book && MemoryStore.normalized($0.text).contains(needle) }
        if entries.count != before { save() }
        return before - entries.count
    }

    func remove(ids: Set<UUID>) {
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    // MARK: - Reading (for Claude)

    /// The newest entries of a book from the last `days` days (nil = all), oldest first, each with date and time
    func read(_ book: Book, days: Int?) -> String {
        var selected = entries(in: book)
        if let days, days > 0, let from = Calendar.current.date(byAdding: .day, value: -(days - 1), to: Calendar.current.startOfDay(for: Date())) {
            selected = selected.filter { $0.created >= from }
        }
        var lines: [String] = []
        var used = 0
        for entry in selected.suffix(Self.readMaxEntries).reversed() {
            let line = "\(Self.stamp.string(from: entry.created)) \(entry.text)"
            guard used + line.count <= Self.readMaxChars else { break }
            used += line.count
            lines.insert(line, at: 0)
        }
        return lines.joined(separator: "\n")
    }

    /// One book as shareable text
    func export(_ book: Book, korean: Bool) -> String {
        ([book.title(korean: korean), ""] + entries(in: book).map { "\(Self.stamp.string(from: $0.created)) \($0.text)" })
            .joined(separator: "\n")
    }

    // MARK: - Helpers

    /// Like the memory: no control characters – but line breaks stay (a diary has paragraphs)
    private static func clean(_ raw: String) -> String {
        let lines = raw.components(separatedBy: .newlines)
            .map { MemoryStore.clean($0) }
            .filter { !$0.isEmpty }
        return String(lines.joined(separator: "\n").prefix(maxChars))
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    private func save() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entries)
            // Encrypted until the iPhone has been unlocked once after a restart
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            print("[Notebook] Saving failed: \(error.localizedDescription)")
        }
    }
}

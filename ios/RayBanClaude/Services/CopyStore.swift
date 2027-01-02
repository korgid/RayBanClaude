import Foundation

/// The sentences the user has copied by hand, newest first. Only on this iPhone
@MainActor
final class CopyStore: ObservableObject {
    static let shared = CopyStore(persistent: !DemoMode.isActive)

    @Published private(set) var all: [CopiedSentence] = []
    private let file: URL?

    init(persistent: Bool) {
        file = persistent ? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("copied-sentences.json") : nil
        if let file { all = StoredList.read(CopiedSentence.self, at: file) }
        if DemoMode.isActive {
            all = [CopiedSentence(text: "그 길은 강을 끼고 산 아래로 이어졌다.", page: 160, book: "오래된 길", at: Date()),
                   CopiedSentence(text: "아이들은 꽃을 꺾지 않고 바라보기만 했다.", page: 161, book: "오래된 길", at: Date())]
        }
    }

    func add(_ text: String, page: Int?, book: String) {
        let book = book.trimmingCharacters(in: .whitespacesAndNewlines)
        save(CopiedSentence.adding(CopiedSentence(text: text, page: page, book: book.isEmpty ? nil : book, at: Date()), to: all))
    }

    func rename(_ id: UUID, book: String) {
        save(all.map { one in
            var one = one
            if one.id == id { one.book = book.isEmpty ? nil : book }
            return one
        })
    }

    func remove(_ id: UUID) { save(all.filter { $0.id != id }) }

    private func save(_ new: [CopiedSentence]) {
        all = new
        guard let file else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(new).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { print("[Copies] Not written: \(error)") }
    }
}

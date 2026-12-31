import Foundation

/// What can happen between the first and the last page of a book, and what the app says and does then (user, 2026-12-31).
/// Decisions only, without camera or voice: checked before every build (ios/Checks/Reading).
struct ReadingPages: Equatable {
    /// Compared with the pages that were read before
    enum Place: Equatable {
        /// The next pages, or nothing that could be said about it
        case fine
        case already([Int])
        case skipped([Int])
        /// Turned back to a page that was not read
        case back(Int)
    }

    private(set) var read: [Int] = []
    private(set) var last: [Int] = []
    private static let remembered = 400
    /// More pages in between: another place was opened on purpose, or it is another book
    private static let mostSkipped = 6
    private static let largest = 3000

    init(read: [Int] = [], last: [Int] = []) { (self.read, self.last) = (read, last) }

    /// "N|118|119", "N|?|119"; empty when no number was seen or the two do not go together (one was misread)
    static func numbers(in line: String) -> [Int]? {
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2, parts[0].uppercased() == "N" else { return nil }
        let found = parts.dropFirst().prefix(2).map { Int($0) }
        let numbers = found.compactMap { $0 }.filter { (1...largest).contains($0) }
        guard found.count == 2 else { return numbers }
        if numbers.count == 2 { return numbers[1] == numbers[0] + 1 ? numbers : [] }
        // One of two open pages has no number (a picture, a new chapter): it follows from the other
        guard let one = numbers.first else { return [] }
        return found[0] == nil ? [one - 1, one].filter { $0 > 0 } : [one, one + 1]
    }

    static func numbers(inAnswer text: String) -> [Int] {
        text.split(whereSeparator: \.isNewline).lazy.compactMap { numbers(in: String($0)) }.first ?? []
    }

    func place(of new: [Int]) -> Place {
        guard let first = new.first, let before = last.last else { return .fine }
        if new.allSatisfy(read.contains) { return .already(new) }
        if first > before + 1, first - before - 1 <= Self.mostSkipped { return .skipped(Array((before + 1)..<first)) }
        if let end = new.last, end < (last.first ?? before) { return .back(first) }
        return .fine
    }

    mutating func finished(_ pages: [Int]) {
        guard !pages.isEmpty else { return }
        read = Array((read.filter { !pages.contains($0) } + pages).suffix(Self.remembered))
        last = pages
    }

    /// The same pages are to be read once more on purpose
    mutating func forget(_ pages: [Int]) {
        read.removeAll(where: pages.contains)
        if last == pages { last = [] }
    }
    mutating func forgetLast() { forget(last) }

    /// "118쪽과 119쪽", "120쪽", "120쪽부터 123쪽"
    static func named(_ pages: [Int]) -> String {
        guard let first = pages.first, let last = pages.last, first != last else { return pages.first.map { "\($0)쪽" } ?? "" }
        return pages.count == 2 ? "\(first)쪽과 \(last)쪽" : "\(first)쪽부터 \(last)쪽"
    }
}

/// Why nothing could be read on a picture; every reason has its own advice. Never "closer": the user cannot hold the book closer
enum ReadingTrouble: String, CaseIterable {
    case noBook = "NOBOOK", dark = "DARK", covered = "COVERED", cutOff = "CUT", bottomCut = "BOTTOM", blurred = "BLURRED"

    /// "UNREADABLE|DARK"
    static func named(in answer: String) -> ReadingTrouble? {
        let words = answer.uppercased()
        guard words.contains("UNREADABLE") else { return nil }
        return allCases.first { words.contains("UNREADABLE|" + $0.rawValue) }
    }

    var korean: String {
        switch self {
        case .noBook: return "사진에 책이 없어요. 다시 찍어야 해요. 책을 봐 주세요."
        case .dark: return "너무 어두워서 다시 찍어야 해요. 불을 밝혀 주세요."
        case .covered: return "글이 가려져서 다시 찍어야 해요. 책 위의 손을 잠깐 치워 주세요."
        case .cutOff: return "책이 사진 밖으로 잘려서 다시 찍어야 해요. 책 가운데를 봐 주세요."
        case .bottomCut: return "책 아래쪽이 잘렸어요. 다시 찍어야 해요. 고개를 조금만 숙여 주세요."
        case .blurred: return "사진이 흐려서 다시 찍어야 해요. 잠깐 움직이지 말아 주세요."
        }
    }

    var english: String {
        switch self {
        case .noBook: return "There is no book on the picture, I have to take it again. Please look at the book."
        case .dark: return "It is too dark, I have to take it again. Please switch a light on."
        case .covered: return "The text is covered, I have to take it again. Please move your hand away for a moment."
        case .cutOff: return "The book is cut off, I have to take it again. Please look at the middle of the book."
        case .bottomCut: return "The lower end of the book is cut off, I have to take it again. Please bend your head a little."
        case .blurred: return "The picture is blurred, I have to take it again. Please hold still for a moment."
        }
    }
}

/// Where the last reading stopped: "이어서 읽어 줘" goes on there, also the next day
struct ReadingBookmark: Codable, Equatable {
    var sentences: [String]
    var terms: [String]
    var read: [Int]
    var last: [Int]
    /// One thing learned, said when the reading goes on another day
    var recap: String?

    var isEmpty: Bool { sentences.isEmpty && last.isEmpty }
}

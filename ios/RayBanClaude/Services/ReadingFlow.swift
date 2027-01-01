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

    /// For the end of a reading: "158쪽부터 163쪽까지", "158쪽과 159쪽"; pages far apart are not a stretch
    static func covered(_ pages: [Int]) -> String {
        let runs = pages.sorted().reduce(into: [[Int]]()) { runs, page in
            if let last = runs.last?.last, page <= last + 1 { runs[runs.count - 1].append(page) } else { runs.append([page]) }
        }
        return runs.map { $0.count > 2 ? named($0) + "까지" : named($0) }.joined(separator: ", ")
    }

    /// "118쪽과 119쪽", "120쪽", "120쪽부터 123쪽"
    static func named(_ pages: [Int]) -> String {
        guard let first = pages.first, let last = pages.last, first != last else { return pages.first.map { "\($0)쪽" } ?? "" }
        return pages.count == 2 ? "\(first)쪽과 \(last)쪽" : "\(first)쪽부터 \(last)쪽"
    }
}

/// Why nothing could be read on a picture; every reason has its own advice. Never "closer": the user cannot hold the book closer
enum ReadingTrouble: String, CaseIterable {
    case noBook = "NOBOOK", dark = "DARK", covered = "COVERED", cutOff = "CUT", blurred = "BLURRED"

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
        case .blurred: return "사진이 흐려서 다시 찍어야 해요. 잠깐 움직이지 말아 주세요."
        }
    }

    var english: String {
        switch self {
        case .noBook: return "There is no book on the picture, I have to take it again. Please look at the book."
        case .dark: return "It is too dark, I have to take it again. Please switch a light on."
        case .covered: return "The text is covered, I have to take it again. Please move your hand away for a moment."
        case .cutOff: return "The book is cut off, I have to take it again. Please look at the middle of the book."
        case .blurred: return "The picture is blurred, I have to take it again. Please hold still for a moment."
        }
    }
}

/// Where text of the page is missing on the picture (user, 2027-01-01: the whole page, not only its lower end)
enum ReadingEdge: String, CaseIterable {
    case bottom, top, left, right, covered

    private var name: String {
        switch self {
        case .bottom: return "아래쪽"
        case .top: return "위쪽"
        case .left: return "왼쪽"
        case .right: return "오른쪽"
        case .covered: return "손에 가린 곳"
        }
    }

    private static func sorted(_ edges: Set<ReadingEdge>) -> [ReadingEdge] { allCases.filter(edges.contains) }

    /// What helps. Never "closer". Cut off on both sides, only farther away helps
    static func advice(_ edges: Set<ReadingEdge>) -> String {
        let far = edges.isSuperset(of: [.bottom, .top]) || edges.isSuperset(of: [.left, .right])
        let hand = edges.contains(.covered) ? "글 위의 손가락을 조금 비켜 주세요." : nil
        let turn = far ? "책을 조금 멀리 들어 주세요." : sorted(edges).compactMap { edge -> String? in
            switch edge {
            case .bottom: return "고개를 조금 숙여 주세요."
            case .top: return "고개를 조금 들어 주세요."
            case .left: return "고개를 왼쪽으로 조금 돌려 주세요."
            case .right: return "고개를 오른쪽으로 조금 돌려 주세요."
            case .covered: return nil
            }
        }.joined(separator: " ")
        return [turn, hand].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// "책 아래쪽이 잘렸어요. 다시 찍어야 해요. …"
    static func again(_ edges: Set<ReadingEdge>, byHand: Bool = false) -> String {
        let cut = sorted(edges).filter { $0 != .covered }.map(\.name)
        let what = cut.isEmpty ? "글이 손에 가렸어요." : "책 \(cut.joined(separator: "과 "))이 잘렸어요."
        if byHand { return "\(what) 다시 찍어야 해요. \(edges == [.covered] ? advice(edges) : "책 전체가 보이게 조금 멀리서 찍어 주세요.")" }
        return "\(what) 다시 찍어야 해요. \(advice(edges))"
    }

    /// Read all the same: which part was missing
    static func missing(_ edges: Set<ReadingEdge>, side: String, byHand: Bool = false) -> String {
        "\(side) \(sorted(edges).map(\.name).joined(separator: "과 "))은 사진에 없어서 보이는 데까지만 읽었어요. \(byHand ? "책 전체가 보이게 조금 멀리서 찍으면 돼요." : advice(edges)) “다시 찍어 줘”라고 하시면 다시 읽을게요."
    }
}

/// Another sound (the alert of a message, Siri, a call) has taken the reading's: when may it go on by itself?
/// iOS does not always say that the sound is free again (user, 2027-01-01: a notification came and the reading stopped for good)
struct SoundReturn: Equatable {
    let takenAt: Date
    private(set) var quietSince: Date?

    /// This app is in front and nothing else is playing
    static let inFront: TimeInterval = 1.5
    /// In front, whatever else is playing: the user is looking at the book's page
    static let inFrontAnyway: TimeInterval = 3
    /// Behind another app or a locked screen, when iOS says nothing: the user may be talking to the Claude app just then
    static let away: TimeInterval = 10
    static let again: TimeInterval = 2

    init(takenAt: Date) { self.takenAt = takenAt }

    /// Asked several times a second
    mutating func mayGoOn(at now: Date, othersPlay: Bool, isInFront: Bool) -> Bool {
        if othersPlay { quietSince = nil } else if quietSince == nil { quietSince = now }
        let gone = now.timeIntervalSince(takenAt)
        if isInFront, gone >= (othersPlay ? Self.inFrontAnyway : Self.inFront) { return true }
        return quietSince.map { now.timeIntervalSince($0) >= Self.away } ?? false
    }

    /// iOS did not give the sound: a little later once more
    mutating func failed(at now: Date) { self.quietSince = now.addingTimeInterval(Self.again - Self.away) }
}

/// Where the last reading stopped: "이어서 읽어 줘" goes on there, also the next day
struct ReadingBookmark: Codable, Equatable {
    var sentences: [String]
    var terms: [String]
    var read: [Int]
    var last: [Int]
    /// One thing learned, said when the reading goes on another day
    var recap: String?
    /// A sentence that goes on overleaf, also when that page is read on another day
    var openEnd: String?

    var isEmpty: Bool { sentences.isEmpty && last.isEmpty }
}

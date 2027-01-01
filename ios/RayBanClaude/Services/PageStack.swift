import Foundation

/// Several pages photographed in one go, then read or explained one after the other (user, 2027-01-01). Which picture is next,
/// and what becomes of one that could not be used. Decisions only: checked before every build (ios/Checks/Reading)
struct PageStack: Equatable {
    struct Picture: Equatable {
        let number: Int
        /// One sharp picture, or several small ones of the same page. Kept only until they have been read
        let files: [URL]
        let takenAt: Date
        /// From the glasses' video: too coarse for the fold
        var isCoarse = false
    }

    private(set) var waiting: [Picture] = []
    /// The one that is being read
    private(set) var now: Picture?
    private(set) var total = 0
    private var tries = 0
    private var triedNumber = 0

    static let most = 40
    static let mostTries = 3

    var isOn: Bool { now != nil || !waiting.isEmpty }
    var hasNext: Bool { !waiting.isEmpty }
    var isFull: Bool { waiting.count >= Self.most }

    mutating func add(_ files: [URL], takenAt: Date, isCoarse: Bool = false) {
        guard !files.isEmpty, !isFull else { return }
        total += 1
        waiting.append(Picture(number: total, files: files, takenAt: takenAt, isCoarse: isCoarse))
    }

    /// The last one was no good: taken again. Returns its files
    mutating func removeLast() -> [URL] {
        guard let last = waiting.popLast() else { return [] }
        if last.number == total { total -= 1 }
        return last.files
    }

    mutating func next() -> Picture? {
        guard now == nil, !waiting.isEmpty else { return nil }
        let picture = waiting.removeFirst()
        if picture.number != triedNumber { (tries, triedNumber) = (0, picture.number) }
        now = picture
        return picture
    }

    /// No answer came: the same picture once more. false = often enough, now it waits for the user
    mutating func again() -> Bool {
        guard let now else { return false }
        tries += 1
        waiting.insert(now, at: 0)
        self.now = nil
        guard tries >= Self.mostTries else { return true }
        tries = 0
        return false
    }

    /// Read, or not to be read at all. Returns its files
    mutating func done() -> [URL] {
        defer { now = nil }
        return now?.files ?? []
    }

    /// "찍어 둔 사진 2/5장째"
    var place: (english: String, korean: String)? {
        guard let now, total > 1 else { return nil }
        return ("Picture \(now.number) of \(total)", "찍어 둔 사진 \(total)장 중 \(now.number)번째")
    }
}

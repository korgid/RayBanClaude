import Foundation

/// Where the voice is on this page, for a player like any other: back and forward by a sentence or by an explanation
/// (user, 2027-01-01: "일반 재생 플레이어처럼")
struct PagePlace: Equatable {
    struct Step: Equatable {
        let text: String
        let isNote: Bool
    }
    enum Jump { case previous, next, previousNote, nextNote }

    private(set) var step: Int
    let all: [Step]
    /// In the book
    let page: Int?

    var steps: Int { all.count }
    /// What is being said, or comes next
    var text: String? { all.indices.contains(step) ? all[step].text : nil }
    /// "설명만": every step is an explanation, so there is nothing between them to jump over
    var hasText: Bool { all.contains { !$0.isNote } }

    /// nil: there is none in this direction
    func target(_ jump: Jump) -> Int? {
        switch jump {
        case .previous: return step > 0 && !all.isEmpty ? min(step, all.count) - 1 : nil
        case .next: return step + 1 < all.count ? step + 1 : nil
        case .previousNote: return all.prefix(max(step, 0)).lastIndex { $0.isNote }
        case .nextNote: return all.indices.dropFirst(step + 1).first { all[$0].isNote }
        }
    }

    /// At once, so that several taps in a row count from where the one before has led
    func moved(to index: Int) -> PagePlace { PagePlace(step: min(max(index, 0), all.count), all: all, page: page) }

    init(step: Int, all: [Step], page: Int?) { (self.step, self.all, self.page) = (step, all, page) }
}

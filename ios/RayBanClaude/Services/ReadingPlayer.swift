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

/// Everything that was read or is being read, for the eyes: the pages before stay above the one that is open
/// (user, 2027-01-02: "기존 읽은 글등을 화면에서 가독성 있게 보이게 해줘")
struct ReadingText: Equatable {
    struct Page: Equatable, Identifiable {
        let id: Int
        /// In the book
        var number: Int?
        var steps: [PagePlace.Step]
        fileprivate var hasText: Bool { steps.contains { !$0.isNote } }
    }

    private(set) var pages: [Page] = []
    /// The page the voice is on, and how far; nil between two pages
    private(set) var now: (page: Int, step: Int)?
    private var made = 0
    private static let most = 40

    static func == (one: ReadingText, other: ReadingText) -> Bool {
        one.pages == other.pages && one.now?.page == other.now?.page && one.now?.step == other.now?.step
    }

    /// The same page grows while its text arrives, gets explanations later and may be heard again: it is never there twice
    mutating func follow(_ place: PagePlace?) {
        guard let place, !place.all.isEmpty else {
            now = nil
            return
        }
        let index: Int
        if let known = pages.lastIndex(where: { Self.isSame($0, place) }) {
            index = known
            if pages[index].steps != place.all { pages[index].steps = place.all }
            if let number = place.page { pages[index].number = number }
        } else {
            made += 1
            pages.append(Page(id: made, number: place.page, steps: place.all))
            pages = Array(pages.suffix(Self.most))
            index = pages.count - 1
        }
        now = (pages[index].id, place.step)
    }

    private static func isSame(_ page: Page, _ place: PagePlace) -> Bool {
        guard page.hasText == place.hasText else { return false }
        if let one = page.number, let other = place.page, one != other { return false }
        let wanted = page.hasText
        let (old, new) = (Set(page.steps.filter { $0.isNote != wanted }.map(\.text)), Set(place.all.filter { $0.isNote != wanted }.map(\.text)))
        // A short sentence may stand on two pages
        return old.intersection(new).count * 2 >= min(old.count, new.count)
    }
}

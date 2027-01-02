import Foundation

// A story for a walk: which ones fit the time, who says what, and the words that steer it. Judgement only, without sound:
// checked before every build (ios/Checks/WalkStory).

struct WalkStory: Equatable, Identifiable {
    /// Chosen in the sample the user listened to (2027-01-02): a woman tells, two men speak
    enum Speaker: Equatable { case narrator, first, second }

    struct Line: Equatable {
        var speaker: Speaker = .narrator
        let text: String
        /// Silence behind it, in seconds
        var rest: TimeInterval = 0.6

        /// Syllables a second in that sample, without the silences between the lines
        private static let syllables = 5.15
        var seconds: TimeInterval { Double(text.unicodeScalars.filter { (0xAC00...0xD7A3).contains($0.value) }.count) / Self.syllables + rest }
    }

    let id: String
    let title: String
    /// Shown on the screen, not said
    let source: String
    let lines: [Line]
    var seconds: TimeInterval { lines.reduce(0) { $0 + $1.seconds } }

    init(id: String, title: String, source: String, script: String) {
        (self.id, self.title, self.source) = (id, title, source)
        lines = script.split(separator: "\n").map { Self.line(String($0)) }.filter { !$0.text.isEmpty }
    }

    private static func line(_ written: String) -> Line {
        var text = written.trimmingCharacters(in: .whitespaces)
        var line = (speaker: Speaker.narrator, rest: 0.6)
        if let mark = text.range(of: " /", options: .backwards), let rest = TimeInterval(text[mark.upperBound...]) {
            line.rest = rest
            text = String(text[..<mark.lowerBound])
        }
        for (mark, speaker) in [("가: ", Speaker.first), ("나: ", .second)] where text.hasPrefix(mark) {
            line.speaker = speaker
            text = String(text.dropFirst(mark.count))
        }
        return Line(speaker: line.speaker, text: text, rest: line.rest)
    }

    // MARK: Which ones

    static let lengths = [5, 10, 20]
    static let range = 3...60
    private static let mostOver: TimeInterval = 60

    /// So many that the walk is filled as well as possible: first those never heard, then those heard longest ago
    /// - Parameter heard: ids, the latest last
    static func chosen(for minutes: Int, heard: [String], from all: [WalkStory] = WalkStory.all) -> [WalkStory] {
        let wanted = TimeInterval(minutes * 60)
        let order = all.filter { !heard.contains($0.id) } + heard.compactMap { id in all.first { $0.id == id } }
        var (taken, total): ([WalkStory], TimeInterval) = ([], 0)
        for story in order {
            let longer = total + story.seconds
            guard taken.isEmpty || (longer <= wanted + mostOver && abs(longer - wanted) < abs(total - wanted)) else { continue }
            taken.append(story)
            total = longer
        }
        return taken
    }

    /// The list of heard ones after one more
    static func heard(_ id: String, in list: [String]) -> [String] { list.filter { $0 != id } + [id] }
}

/// The stories of one walk, and where the voice is
struct WalkTelling: Equatable {
    struct Step: Equatable {
        let line: WalkStory.Line
        /// Number of the story it belongs to
        let story: Int
        /// The last line of a story: it counts as heard
        var ends = false
    }

    let id: UUID
    let minutes: Int
    let stories: [WalkStory]
    let steps: [Step]
    private(set) var at = 0
    /// Stopped by the user
    var isHeld = false

    /// Shorter walks go in a circle anyway
    private static let turnsFrom = 10
    private static let muchShorter: TimeInterval = 180

    init(minutes: Int, stories: [WalkStory], id: UUID = UUID()) {
        (self.id, self.minutes, self.stories) = (id, minutes, stories)
        let total = stories.reduce(0) { $0 + $1.seconds }
        let isShort = TimeInterval(minutes * 60) - total > Self.muchShorter
        var steps = [Step(line: .init(text: "산책 이야기를 들려드릴게요." + (isShort ? " 지금 있는 이야기를 다 모으면 \(Int((total / 60).rounded()))분쯤이에요." : "")
                                      + " 답은 안 하셔도 돼요. 편한 속도로 걸으면서 들으세요.", rest: 1.2), story: 0)]
        // The way back is announced between two stories, where the half is nearest
        var passed: TimeInterval = 0
        let ends = stories.map { story -> TimeInterval in passed += story.seconds; return passed }
        let turn = minutes >= Self.turnsFrom ? ends.dropLast().indices.min { abs(ends[$0] - total / 2) < abs(ends[$1] - total / 2) } : nil
        for (number, story) in stories.enumerated() {
            steps.append(Step(line: .init(text: (number == 0 ? "오늘의 이야기예요. " : "다음 이야기예요. ") + story.title + ".", rest: 1.5), story: number))
            steps += story.lines.map { Step(line: $0, story: number) }
            steps[steps.count - 1].ends = true
            if number == turn { steps.append(Step(line: .init(text: "절반쯤 걸으셨어요. 왔던 길로 돌아가실 거라면, 지금쯤 돌아서시면 돼요.", rest: 1.5), story: number)) }
        }
        steps.append(Step(line: .init(text: "오늘 이야기는 여기까지예요. 남은 길도 천천히 걸으세요.", rest: 0.5), story: max(stories.count - 1, 0)))
        self.steps = steps
    }

    var step: Step? { steps.indices.contains(at) ? steps[at] : nil }
    var isOver: Bool { at >= steps.count }
    var story: WalkStory? { step.flatMap { stories.indices.contains($0.story) ? stories[$0.story] : nil } }
    var number: Int { (step?.story ?? stories.count - 1) + 1 }
    var canGoOn: Bool { step.map { $0.story + 1 < stories.count } ?? false }
    /// Said soon: made while the line before is heard
    var soon: ArraySlice<Step> { steps.dropFirst(at + 1).prefix(2) }

    /// - Returns: the story that is now heard to its end
    mutating func advance() -> WalkStory? {
        guard let done = step else { return nil }
        at += 1
        return done.ends ? stories[done.story] : nil
    }

    /// false: this is the last one
    mutating func next() -> Bool {
        guard let now = step, let place = start(of: now.story + 1) else { return false }
        at = place
        return true
    }

    /// From the beginning of this story, or the one before when it has only just begun (as with every player)
    mutating func back() {
        guard let now = step, let place = start(of: now.story) else { return }
        at = now.story > 0 && at - place <= Self.justBegun ? start(of: now.story - 1) ?? place : place
    }
    /// From the beginning of this story, whatever has been heard of it
    mutating func again() {
        if let now = step, let place = start(of: now.story) { at = place }
    }
    private static let justBegun = 2

    /// The line with its title
    private func start(of story: Int) -> Int? {
        guard stories.indices.contains(story) else { return nil }
        return steps.indices.first { steps[$0].story == story && steps[$0].line.text.hasSuffix(stories[story].title + ".") }
    }
}

/// What the user wants with the stories, by meaning and not by fixed words
enum WalkWish: Equatable {
    /// nil: how long was not said
    case start(minutes: Int?)
    case stop, hold, goOn, next, again

    private static let maxLetters = 40

    /// - Parameter tells: a story is being told, so that short words are meant for it
    static func of(_ spoken: String, tells: Bool) -> WalkWish? {
        let text = compact(spoken)
        guard !text.isEmpty, text.count <= maxLetters else { return nil }
        let names = has(text, "산책.*(이야기|얘기)|(이야기|얘기).*산책|걸으면서.*(이야기|얘기)|걷는동안.*(이야기|얘기)")
        let refuses = has(text, "(지마|지말|말고|말아|안들을|안들어|싫어|필요없)")
        if names || tells {
            if has(text, names ? "(그만|종료|끝내|끝낼|꺼줘|꺼$|끄자|취소|중지|안들을|안들어)" : "^(민자야)?(이제|그럼|음)*(이야기|얘기)?(는|은|를|을)?(이제|그만|종료|끝|됐어|꺼|그만들을|그만할|안들을)+(해|할|들을|내|낼|줘)*(게|래|줘|요|자|거야)*$") { return .stop }
        }
        if tells, !refuses {
            let end = "(해|할|있어|줘|봐|갈|가|게|요|주세요|자|들려|재생|틀어|시작|부탁해)*$"
            if has(text, "^(음|잠깐만)*(멈춰|멈추|잠깐|잠시|잠깐만|일시정지|정지|스톱|기다려)+(만|멈춰|정지|기다려|있어)*" + end) { return .hold }
            if has(text, "^(아까|그)?(이야기|얘기)?(이어서|이어|계속|다시시작|다시재생|재생)(이야기|얘기)?(를|을)?(들을|들려|이야기|얘기|말)*" + end) { return .goOn }
            if has(text, "^(그)?(다음|다른|딴)(거|것|이야기|얘기)?(로|으로|를|을|는|은)?(넘어|넘겨|바꿔)*" + end) || has(text, "^(이거|이이야기|이얘기)?(는|은)?(넘어가|넘겨|건너뛰)" + end) { return .next }
            if has(text, "^(이|그|이번|방금)?(이야기|얘기|거)?(를|을)?(처음부터|다시|한번더|다시한번|못들었어)+(이야기|얘기)?(를|을)?" + end) { return .again }
        }
        guard names, !refuses, !has(text, "산책(하기)?(좋은|코스)|날씨|(뭐야|뭐지|무엇|왜|어떻게|언제|얼마|추천|써줘|적어|몇개|몇편)"),
              has(text, "(들려|들을|듣|틀어|켜|시작|해줘|해봐|읽어|부탁|하나|한편|할래|재생)|(이야기|얘기)$|분(짜리|만|정도|쯤)?$") else { return nil }
        return .start(minutes: minutes(in: text))
    }

    enum Answer: Equatable { case minutes(Int), no }
    /// To "몇 분 걸으실 거예요?"
    static func answer(_ spoken: String) -> Answer? {
        let text = compact(spoken)
        guard text.count <= 20 else { return nil }
        // "30분 뒤에 깨워 줘", "이분이 누구야" are about something else
        guard !has(text, "(뒤에|후에|있다가|이따|알람|타이머|깨워|전에|누구|뭐야|어때|안내|날씨|일정|예약|알려)") else { return nil }
        if let minutes = minutes(in: text) { return .minutes(minutes) }
        if has(text, "^(아니|아니야|아니요|아뇨|됐어|됐어요|괜찮아|괜찮아요|취소|취소해줘|그만|안할래|안들을래|나중에|나중에할게|다음에)+$") { return .no }
        // "잠깐만" asks for a moment, "잠깐 걸을 거야" is a short walk
        if has(text, "^(제일|가장|좀|조금)?(짧|금방|잠깐(?!만?$))") { return .minutes(WalkStory.lengths[0]) }
        if has(text, "^(제일|가장|좀|조금)?(길|긴|오래)") { return .minutes(WalkStory.lengths[2]) }
        if has(text, "^(음|글쎄|잘)*(아무거나|알아서|네|예|응|그래|좋아|보통|중간|적당히|몰라|모르겠)") { return .minutes(WalkStory.lengths[1]) }
        // Only the number: "십", "20"
        if let number = number(text) { return .minutes(held(number)) }
        return nil
    }

    static func minutes(in text: String) -> Int? {
        if has(text, "(한|1)시간반") { return held(90) }
        if has(text, "(한|1)시간") { return held(60) }
        if has(text, "(반|삼십|30)시간|반시간") { return held(30) }
        guard let found = text.range(of: "([0-9]+|[일이삼사오육칠팔구십]+)분", options: .regularExpression) else { return nil }
        return number(String(text[found].dropLast())).map(held)
    }

    private static func held(_ minutes: Int) -> Int { min(max(minutes, WalkStory.range.lowerBound), WalkStory.range.upperBound) }

    /// "이십오" = 25
    private static func number(_ text: String) -> Int? {
        if let number = Int(text) { return number > 0 ? number : nil }
        let digits = Array("일이삼사오육칠팔구")
        var (sum, digit) = (0, 0)
        for letter in text {
            if letter == "십" {
                sum += max(digit, 1) * 10
                digit = 0
            } else if digit == 0, let place = digits.firstIndex(of: letter) { digit = place + 1 } else { return nil }
        }
        return sum + digit > 0 ? sum + digit : nil
    }

    private static func compact(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }
    private static func has(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
}

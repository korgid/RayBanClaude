import Foundation

// Power save, ending, a locked iPhone, and other apps that want the sound. Judgement only, without iPhone or sound:
// checked before every build (ios/Checks/Rest).

/// "절전", "클로드 종료": commands about resting, done at once without asking the API
enum RestCommand: Equatable {
    /// Microphone, sound and camera off until the app is called again
    case sleep
    /// The conversation in the Claude app shall end. This app cannot reach into it; it can only take the sound away
    /// and not hand it back
    case endClaude

    /// What may follow the command: "종료해 주세요", "켜 줄래", "할게요" (example: 앱종료해주세요 – https://regex101.com/?regex=%28%EC%A3%BC%EC%84%B8%EC%9A%94%29%24)
    private static let politeEnd = "(주세요|줄래요?|줄래|주실래요|줘요|해요|할게요?|하자|합니다|합시다|부탁해요?)$"
    private static let sleepWords: Set<String> = ["절전", "절전모드", "절전해", "절전해줘", "절전켜", "절전켜줘", "절전시작", "절전모드로", "절전모드켜줘", "절전모드로해줘",
                                                  "절전모드로바꿔줘", "앱종료", "앱종료해", "앱종료해줘", "앱꺼줘", "앱꺼", "이제쉬어", "쉬어", "powersave", "sleep", "gotosleep"]
    private static let endClaudeWords: Set<String> = ["클로드종료", "클로드종료해", "클로드종료해줘", "클로드꺼줘", "클로드꺼", "클로드그만", "클로드대화종료", "클로드대화종료해줘",
                                                      "클로드대화꺼줘", "클로드음성종료", "클로드음성꺼줘", "stopclaude", "endclaude"]

    /// The whole sentence has to be the command: "절전 모드가 뭐야" is a question
    static func command(in text: String) -> RestCommand? {
        let words = compact(text)
        // "앱 종료해 주세요" is "앱 종료해 줘", "절전 모드 할게" is "절전 모드"
        let bare = words.replacingOccurrences(of: politeEnd, with: "", options: .regularExpression)
        let forms = bare == words ? [words] : [words, bare, bare + "줘"]
        if forms.contains(where: sleepWords.contains) { return .sleep }
        return forms.contains(where: endClaudeWords.contains) ? .endClaude : nil
    }

    /// "앱 종료" ends a reading, too; "절전" keeps the book
    static func endsAll(_ text: String) -> Bool {
        let words = compact(text)
        return command(in: text) == .sleep && (words.contains("종료") || words.contains("꺼"))
    }
}

private func compact(_ text: String) -> String {
    String(text.lowercased().filter { $0.isLetter || $0.isNumber })
}

/// Said to Siri ("안경 클로드 질문") while this app is not in front, perhaps on a locked iPhone. iOS lets no app open another
/// one or switch the microphone on from there. What needs that is kept and done as soon as this app is in front.
enum LockedRequest: Equatable {
    /// A route, a playlist, a photo, meeting listening: kept for later
    case later
    /// Works at once, locked or not
    case sleep
    case stopMeeting
    case stopReading
    /// The Claude app's conversation cannot be ended from here
    case endClaude

    private static let questionWords = ["뭐", "무엇", "뭔", "어떻게", "왜", "언제", "얼마", "추천", "알려", "이란", "방법", "하지마", "말고"]
    private static let endings = ["종료", "그만", "취소", "중지", "끝내", "꺼줘"]
    private static let maxLetters = 40

    static func of(_ text: String) -> LockedRequest? {
        switch RestCommand.command(in: text) {
        case .sleep: return .sleep
        case .endClaude: return .endClaude
        case nil: break
        }
        if ReadingPlanner.asksToStop(text) { return .stopReading }
        if ReadingPlanner.asksToStart(text) { return .later }
        // Both begin with a question of the app, so they need the microphone
        if case .start = FocusWish.of(text, runs: false) { return .later }
        if ThinkWish.of(text) != nil { return .later }
        let words = compact(text)
        // The same words as in front of the app, the live translation included
        if MeetingCommands.asksToStopAnything(text) { return .stopMeeting }
        // "길 안내 그만": there is nothing to open for that once the iPhone is unlocked
        guard !endings.contains(where: words.contains) else { return nil }
        if MeetingCommands.asksToStart(text) || MeetingCommands.asksToInterpret(text) { return .later }
        if case .route = FreeCommand.of(text, playlists: [], saved: [], now: Date(), calendar: .current) { return .later }
        guard words.count <= maxLetters, !text.contains("?"), !questionWords.contains(where: words.contains) else { return nil }
        return isRoute(words) || isPlaylist(words) || isPhoto(words) ? .later : nil
    }

    private static func isRoute(_ words: String) -> Bool {
        words.contains("길안내") || words.contains("길찾")
            || words.range(of: "(으로|로|까지|집|회사)(가는길)?(안내|가자$|가줘|데려다|내비|네비)", options: .regularExpression) != nil
    }

    private static func isPlaylist(_ words: String) -> Bool {
        (words.contains("유튜브") || words.contains("재생목록")) && ["틀어", "재생해", "켜", "열어", "들려"].contains(where: words.contains)
    }

    private static func isPhoto(_ words: String) -> Bool {
        words.contains("사진") && ["분석", "찍어", "봐", "설명", "읽어"].contains(where: words.contains)
    }
}

/// One request that waits until this app is in front again. Kept on the iPhone, because iOS may close the app meanwhile.
struct WaitingRequest: Codable, Equatable {
    let text: String
    let askedAt: Date

    /// Nobody expects a route from half an hour ago to open by itself
    static let lifetime: TimeInterval = 10 * 60

    func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(askedAt)
        return age >= 0 && age < Self.lifetime
    }

    private static let key = "RayBanClaudeWaitingRequest"

    func save(in defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    static var isStored: Bool { UserDefaults.standard.data(forKey: key) != nil }

    /// Handed out once
    static func take(from defaults: UserDefaults = .standard, now: Date = Date()) -> WaitingRequest? {
        guard let data = defaults.data(forKey: key) else { return nil }
        defaults.removeObject(forKey: key)
        guard let request = try? JSONDecoder().decode(WaitingRequest.self, from: data), request.isFresh(at: now) else { return nil }
        return request
    }
}

/// During a meeting another app or a call has taken the sound. The iPhone has one microphone for all: if this app took it
/// back a few seconds later, it would cut the Claude app or a call off in the middle.
struct SoundHold {
    private var takenAt: Date?
    private var lastForeign = Date.distantPast
    private var callSeen = false

    /// Without a word from iOS that the other app is done, the sound counts as free after this much silence
    static let quiet: TimeInterval = 60

    var isHeld: Bool { takenAt != nil }

    mutating func taken(at now: Date, byCall: Bool) {
        takenAt = now
        lastForeign = now
        callSeen = byCall
    }

    /// iOS gave the sound back, or the user has opened this app
    mutating func givenBack() { takenAt = nil }

    /// - Returns: true when the meeting may listen again
    mutating func mayListen(otherSound: Bool, callInProgress: Bool, now: Date) -> Bool {
        guard takenAt != nil else { return true }
        if callInProgress { callSeen = true }
        if otherSound || callInProgress { lastForeign = now }
        guard !otherSound, !callInProgress else { return false }
        guard callSeen || now.timeIntervalSince(lastForeign) >= Self.quiet else { return false }
        takenAt = nil
        return true
    }
}

/// The rule for every function (user, 2027-01-02: "음악을 듣다가 기능을 하다가 기능이 종료되면 음악이 자동 재생"): whoever ends without giving
/// the sound back is caught here. iOS lets interrupted music go on only when this app lets go of the sound
struct MusicReturn {
    private var idleSince: Date?

    /// Nobody speaks, listens or works for so long: the function is over. Longer than every pause inside one
    static let idle: TimeInterval = 3
    /// Something of this app still made a sound when it was given back, and iOS reported "busy": once more after these waits
    static let again: [TimeInterval] = [0.3, 0.7, 1.5, 3]
    /// A music app that goes on by itself is heard by then
    static let heardWithin: TimeInterval = 6

    var isWaiting: Bool { idleSince != nil }

    /// - Parameter holds: this app has the sound, or has made one
    /// - Parameter busy: some function is running
    /// - Returns: true when the sound has to be given back now
    mutating func isDue(holds: Bool, busy: Bool, now: Date) -> Bool {
        guard holds, !busy else {
            idleSince = nil
            return false
        }
        let since = idleSince ?? now
        idleSince = since
        guard now.timeIntervalSince(since) >= Self.idle else { return false }
        idleSince = nil
        return true
    }

    /// The wait before the next try; nil = no further one
    static func wait(afterTry tries: Int) -> TimeInterval? { again.indices.contains(tries) ? again[tries] : nil }
}

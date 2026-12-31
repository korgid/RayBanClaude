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

    private static let sleepWords: Set<String> = ["절전", "절전모드", "절전해", "절전해줘", "절전켜", "절전켜줘", "절전시작", "절전모드로", "절전모드켜줘", "절전모드로해줘",
                                                  "절전모드로바꿔줘", "앱종료", "앱종료해", "앱종료해줘", "앱꺼줘", "앱꺼", "이제쉬어", "쉬어", "powersave", "sleep", "gotosleep"]
    private static let endClaudeWords: Set<String> = ["클로드종료", "클로드종료해", "클로드종료해줘", "클로드꺼줘", "클로드꺼", "클로드그만", "클로드대화종료", "클로드대화종료해줘",
                                                      "클로드대화꺼줘", "클로드음성종료", "클로드음성꺼줘", "stopclaude", "endclaude"]

    /// The whole sentence has to be the command: "절전 모드가 뭐야" is a question
    static func command(in text: String) -> RestCommand? {
        let words = compact(text)
        if sleepWords.contains(words) { return .sleep }
        return endClaudeWords.contains(words) ? .endClaude : nil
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
    private static let maxLetters = 40

    static func of(_ text: String) -> LockedRequest? {
        switch RestCommand.command(in: text) {
        case .sleep: return .sleep
        case .endClaude: return .endClaude
        case nil: break
        }
        if ReadingPlanner.asksToStop(text) { return .stopReading }
        if ReadingPlanner.asksToStart(text) { return .later }
        let words = compact(text)
        if ["회의듣기", "회의", "미팅"].contains(where: words.hasPrefix), words.count <= 14,
           ["종료", "끝내", "그만", "중지", "꺼"].contains(where: words.contains) { return .stopMeeting }
        guard words.count <= maxLetters, !text.contains("?"), !questionWords.contains(where: words.contains) else { return nil }
        return isRoute(words) || isPlaylist(words) || isPhoto(words) || isMeetingStart(words) ? .later : nil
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

    private static func isMeetingStart(_ words: String) -> Bool {
        words == "회의듣기" || (words.hasPrefix("회의듣기") && ["시작", "켜", "해줘"].contains(where: words.contains)) || words == "회의들어줘"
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

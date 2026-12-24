import Foundation

/// Where the user wants to hear the app while a car is connected
enum ListeningPlace: String {
    case car
    case glasses
}

/// Decisions about car and glasses, kept apart from the iPhone's audio system so that the build can check them
/// (ios/Checks/Listening).
enum ListeningPlanner {
    enum Kind: Equatable {
        case glasses
        case car
        case headset
        case phone
    }

    struct Device: Equatable {
        let id: String
        let kind: Kind
    }

    /// iOS does not tell an app whether a Bluetooth voice device is a car. Everything that is neither the glasses nor
    /// named like something worn on the head counts as one: cars carry any name ("KIA MOTORS", "My Car", "K5").
    static func kindOfVoiceDevice(name: String) -> Kind {
        let lowered = name.lowercased()
        return headsetWords.contains { lowered.contains($0) } ? .headset : .car
    }

    private static let headsetWords = ["airpods", "에어팟", "buds", "버즈", "beats", "headphone", "헤드폰", "earphone", "이어폰", "earbud",
                                       "headset", "헤드셋", "wh-", "wf-", "bose", "jabra", "qcy", "soundcore", "shokz", "openrun",
                                       "aftershokz", "plantronics", "sennheiser", "tws", "hearing", "보청기"]

    /// The device that has to be selected; nil = leave it to iOS.
    /// - Parameter available: everything that can be chosen now, `current`: what iOS uses right now
    static func target(available: [Device], current: Device?, place: ListeningPlace) -> Device? {
        let glasses = available.first { $0.kind == .glasses }
        let car = available.first { $0.kind == .car }
        if let glasses {
            // In the car the car comes first, until the user asks for the glasses
            if let car, place == .car { return current?.kind == .car ? current : car }
            return glasses
        }
        if let current, current.kind != .phone { return current }
        return car ?? available.first { $0.kind == .headset }
    }

    /// Every ride starts with the car: a choice for the glasses ends when it has not been used for this long
    /// (the app sleeps between two conversations and does not see the car leave)
    static let choiceLifetime: TimeInterval = 60 * 60

    static func place(stored: ListeningPlace?, lastUsed: Date?, now: Date) -> ListeningPlace {
        guard stored == .glasses, let lastUsed else { return .car }
        let age = now.timeIntervalSince(lastUsed)
        return age >= 0 && age < choiceLifetime ? .glasses : .car
    }

    /// The glasses are connected and no car is: the ride is over
    static func rideIsOver(available: [Device]) -> Bool {
        available.contains { $0.kind == .glasses } && !available.contains { $0.kind == .car }
    }

    // MARK: - Voice command

    /// "안경으로 듣기", "소리 안경으로 바꿔 줘", "차로 들을게", "listen on the glasses" – the whole sentence has to be the command;
    /// "차로 가는 길 들려 줘" or "안경으로 사진 찍어 줘" are questions for Claude.
    static func command(in text: String) -> ListeningPlace? {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        if matches(compact, "^\(lead)안경(스피커)?(으로|로|에서|쪽으로)?\(filler)(\(listen)|\(change))$") { return .glasses }
        if matches(compact, "^\(lead)\(car)(스피커)?(으로|로|에서|쪽으로)?\(filler)\(listen)$") { return .car }
        // "차로 바꿔 줘" alone may mean a route by car – with "소리" it is about the sound
        if compact.contains("소리"), matches(compact, "^\(lead)\(car)(스피커)?(으로|로|쪽으로)?\(filler)\(change)$") { return .car }
        if matches(compact, "^(listen|switch|sound|play)(back)?(to|on|through|over)?(the|my)?glasses$") { return .glasses }
        if matches(compact, "^(listen|switch|sound|play)(back)?(to|on|through|over)?(the|my)?car(speakers?)?$") { return .car }
        return nil
    }

    private static let lead = "(이제|그럼|그냥|다시|지금부터|앞으로|나는|나|소리를|소리는|소리|음성을|음성은|음성)*"
    private static let filler = "(다시|계속|이제|그냥|좀|소리를|소리가|소리|음성을|음성)*"
    private static let car = "(자동차|차량|차안|차)"
    private static let listen = "(듣기(로)?(시작)?(해줘요?|해주세요|바꿔줘요?|바꿔주세요|전환|전환해줘요?|할게요?|모드)?|듣자|듣고싶어요?|듣게해줘요?|들을게요?|들을래요?|들을거야|들려줘요?|들려주세요|들어줘요?)"
    private static let change = "(바꿔|바꿔줘요?|바꿔주세요|바꿀게요?|전환|전환해줘요?|전환해주세요|돌려줘요?|돌려주세요|연결해줘요?|연결해주세요|나오게해줘요?|나오게해주세요|보내줘요?|보내주세요)"

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}

/// A conversation that a phone call has interrupted. Declined: it goes on where it stopped, on the same device.
/// Answered: the call has priority, the app lets go of everything.
struct CallPause {
    enum Step: Equatable {
        /// Nothing to do yet
        case wait
        /// The call was turned down or stopped ringing
        case resume
        /// The user is talking, it was no call at all, or it took too long
        case release
    }

    let startedAt: Date
    /// What had not been spoken yet
    var rest: String
    let wasListening: Bool
    private(set) var callSeen = false
    private(set) var answered = false

    /// A sound that belongs to no phone call (another app, Siri) is recognized after this time
    static let callAppearsWithin: TimeInterval = 1
    /// After this long nobody waits for the rest of an old answer
    static let maxAge: TimeInterval = 150

    init(startedAt: Date, rest: String, wasListening: Bool) {
        self.startedAt = startedAt
        self.rest = rest
        self.wasListening = wasListening
    }

    mutating func noteCalls(ringingOrActive: Bool, connected: Bool) {
        if ringingOrActive { callSeen = true }
        if connected { answered = true }
    }

    func step(callInProgress: Bool, now: Date) -> Step {
        let age = now.timeIntervalSince(startedAt)
        if answered { return .release }
        if callInProgress { return .wait }
        guard callSeen else { return age < Self.callAppearsWithin ? .wait : .release }
        return age < Self.maxAge ? .resume : .release
    }
}

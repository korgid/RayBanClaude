import Foundation

/// Where the user wants to hear the app: the Meta glasses, or any other Bluetooth device (car, speaker, earphones)
enum ListeningPlace: String {
    /// Nothing chosen: a car comes first, otherwise the glasses
    case automatic
    case glasses
    case other
}

/// Decisions about the glasses and other Bluetooth devices, kept apart from the iPhone's audio system so that the build
/// can check them (ios/Checks/Listening).
enum ListeningPlanner {
    enum Kind: Equatable {
        case glasses
        case car
        case speaker
        case headset
        case phone

        /// A Bluetooth device that is not the glasses
        var isOther: Bool { self == .car || self == .speaker || self == .headset }
    }

    struct Device: Equatable {
        let id: String
        let kind: Kind
    }

    /// iOS does not tell an app what a Bluetooth voice device is. Everything that is not named like something worn on
    /// the head or like a speaker counts as a car: cars carry any name ("KIA MOTORS", "My Car", "K5").
    static func kindOfVoiceDevice(name: String) -> Kind {
        let lowered = name.lowercased()
        if speakersAmongHeadsets.contains(where: { lowered.contains($0) }) { return .speaker }
        if headsetWords.contains(where: { lowered.contains($0) }) { return .headset }
        return speakerWords.contains { lowered.contains($0) } ? .speaker : .car
    }

    /// Music sound (A2DP) instead of a voice link, as during a reading: iOS calls it by another name, and glasses and earphones were
    /// taken for a loudspeaker, so that every word without "민자야" was thrown away (user, 2027-01-02: "말해고 안들어").
    /// A name that says nothing counts as earphones until the microphone hears the app itself through them (`isLoud`)
    /// Every way iOS names a place the sound comes out of. Complete on purpose: a place that is missing here was the fault
    enum Output: CaseIterable { case iPhone, cable, voiceLink, musicLink, lowEnergy, car, unknown }

    static func isOnEars(_ output: Output, name: String, isGlasses: Bool, isLoud: Bool = false) -> Bool {
        switch output {
        case .iPhone, .car, .unknown: return false
        case .cable, .lowEnergy: return true
        case .voiceLink: return isGlasses || kindOfVoiceDevice(name: name) == .headset
        case .musicLink: return isOnEars(name: name, isGlasses: isGlasses, isLoud: isLoud)
        }
    }

    static func isOnEars(name: String, isGlasses: Bool, isLoud: Bool) -> Bool {
        if isGlasses { return true }
        let lowered = name.lowercased()
        if speakersAmongHeadsets.contains(where: { lowered.contains($0) }) { return false }
        if headsetWords.contains(where: { lowered.contains($0) }) { return true }
        return !isLoud && !(speakerWords + carWords).contains { lowered.contains($0) }
    }
    private static let carWords = ["car", "자동차", "차량", "kia", "기아", "hyundai", "현대", "genesis", "제네시스", "bmw", "benz", "mercedes", "audi", "volvo", "toyota", "honda", "lexus",
                                   "tesla", "renault", "르노", "ssangyong", "kgm", "chevrolet", "쉐보레", "volkswagen", "sync", "uconnect", "handsfree", "hands-free"]

    private static let headsetWords = ["airpods", "에어팟", "buds", "버즈", "beats", "headphone", "헤드폰", "earphone", "이어폰", "earbud",
                                       "headset", "헤드셋", "wh-", "wf-", "bose qc", "quietcomfort", "jabra", "qcy", "soundcore", "shokz", "openrun",
                                       "aftershokz", "plantronics", "sennheiser", "tws", "hearing", "보청기",
                                       "lg tone", "lg-tone", "톤프리", "톤 프리", "tone free", "hbs-", "airdots", "earfun", "nothing ear", "cmf", "tozo", "momentum", "liberty", "freebuds", "에어로핏", "aerofit", "neckband", "넥밴드"]
    /// Speakers of makers that are known for earphones
    private static let speakersAmongHeadsets = ["beats pill", "soundcore mini", "soundcore motion", "soundcore flare", "soundcore boom", "soundcore rave", "soundcore 2", "soundcore 3", "soundcore select", "jabra speak"]
    private static let speakerWords = ["speaker", "스피커", "jbl", "marshall", "soundlink", "bose", "boombox", "ue boom", "megaboom", "wonderboom",
                                       "srs-", "homepod", "soundbar", "사운드바", "harman", "britz", "브리츠", "bang", "beosound", "sonos", "echo", "stanmore", "emberton"]

    /// The device that has to be selected; nil = leave it to iOS.
    /// - Parameter available: everything that can be chosen now, `current`: what iOS uses right now
    static func target(available: [Device], current: Device?, place: ListeningPlace) -> Device? {
        let glasses = available.first { $0.kind == .glasses }
        let car = available.first { $0.kind == .car }
        if let glasses {
            switch place {
            case .glasses: return glasses
            // In the car the car comes first; a speaker or earphones only when the user asks for them
            case .automatic: return car == nil ? glasses : current?.kind == .car ? current : car
            case .other: return other(available: available, current: current) ?? glasses
            }
        }
        if let current, current.kind != .phone { return current }
        return other(available: available, current: nil)
    }

    /// The other device in use, otherwise car before speaker before earphones
    private static func other(available: [Device], current: Device?) -> Device? {
        if let current, current.kind.isOther { return current }
        return [Kind.car, .speaker, .headset].lazy.compactMap { kind in available.first { $0.kind == kind } }.first
    }

    /// A choice ends when it has not been used for this long (the app sleeps between two conversations and does not see
    /// the car leave)
    static let choiceLifetime: TimeInterval = 60 * 60

    static func place(stored: ListeningPlace?, lastUsed: Date?, now: Date) -> ListeningPlace {
        guard let stored, let lastUsed else { return .automatic }
        let age = now.timeIntervalSince(lastUsed)
        return age >= 0 && age < choiceLifetime ? stored : .automatic
    }

    /// The glasses are connected and nothing else is: there is nothing left to choose between
    static func choiceIsOver(available: [Device]) -> Bool {
        available.contains { $0.kind == .glasses } && !available.contains { $0.kind.isOther }
    }

    /// What the button shows, and what one tap turns around: glasses or other device
    static func shown(place: ListeningPlace, available: [Device]) -> ListeningPlace {
        guard place == .automatic else { return place }
        if available.contains(where: { $0.kind == .car }) { return .other }
        // Without the glasses the sound is in the earphones or the speaker: "안경으로 듣는 중" was wrong then
        return !available.contains { $0.kind == .glasses } && available.contains { $0.kind.isOther } ? .other : .glasses
    }

    // MARK: - Voice command

    /// "안경으로 듣기", "블루투스로 바꿔 줘", "스피커로 듣기", "차로 들을게", "listen on the glasses" – the whole sentence has to be the command;
    /// "차로 가는 길 들려 줘" or "안경으로 사진 찍어 줘" are questions for Claude.
    static func command(in text: String) -> ListeningPlace? {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        if matches(compact, "^\(lead)안경(스피커)?(으로|로|에서|쪽으로)?\(filler)(\(listen)|\(change))$") { return .glasses }
        if matches(compact, "^\(lead)\(car)(스피커)?(으로|로|에서|쪽으로)?\(filler)\(listen)$") { return .other }
        if matches(compact, "^\(lead)\(device)(으로|로|에서|쪽으로)?\(filler)(\(listen)|\(change))$") { return .other }
        // "스피커로 해 줘", "소리 안경으로": short, and only with the place as a direction
        if matches(compact, "^\(lead)안경(스피커)?(으로|로)해(줘요?|주세요)$") || matches(compact, "^(이제|그럼)?(소리|음성)[를는]?안경(으로|로)$") { return .glasses }
        if matches(compact, "^\(lead)\(device)(으로|로)해(줘요?|주세요)$") || matches(compact, "^(이제|그럼)?(소리|음성)[를는]?\(device)(으로|로)$") { return .other }
        // "차로 바꿔 줘" alone may mean a route by car – with "소리" it is about the sound
        if compact.contains("소리"), matches(compact, "^\(lead)\(car)(스피커)?(으로|로|쪽으로)?\(filler)\(change)$") { return .other }
        if matches(compact, "^(listen|switch|sound|play)(back)?(to|on|through|over)?(the|my)?glasses$") { return .glasses }
        if matches(compact, "^(listen|switch|sound|play)(back)?(to|on|through|over)?(the|my|other)*(car|bluetooth|speaker|device|headphones|earphones)(speakers?|device)?$") { return .other }
        return nil
    }

    private static let lead = "(이제|그럼|그냥|다시|지금부터|앞으로|나는|나|소리를|소리는|소리|음성을|음성은|음성)*"
    private static let filler = "(다시|계속|이제|그냥|좀|소리를|소리가|소리|음성을|음성)*"
    private static let car = "(자동차|차량|차안|차)"
    private static let device = "(다른|딴)?(블루투스|스피커|기기|장치|이어폰|헤드폰|헤드셋|에어팟|버즈)(스피커|기기|장치|이어폰|헤드폰|헤드셋)?"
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
    /// In the middle of a book: a short sound must not end an answer either
    var readsBook = false
    private var waitsForSound: Bool { wasListening || readsBook }
    private(set) var callSeen = false
    private(set) var answered = false
    /// It was no call, and the sound is free again (Siri has closed, a short sound is over)
    private(set) var soundIsBack = false

    /// A sound that belongs to no phone call (another app, Siri) is recognized after this time
    static let callAppearsWithin: TimeInterval = 1
    /// The app was waiting for the user's words: that long the sound may take to come back
    static let listeningReturnsWithin: TimeInterval = 6
    /// After this long nobody waits for the rest of an old answer
    static let maxAge: TimeInterval = 150

    init(startedAt: Date, rest: String, wasListening: Bool, readsBook: Bool = false) {
        self.startedAt = startedAt
        self.rest = rest
        self.wasListening = wasListening
        self.readsBook = readsBook
    }

    mutating func noteCalls(ringingOrActive: Bool, connected: Bool) {
        if ringingOrActive { callSeen = true }
        if connected { answered = true }
    }

    /// Only counts while the user was being listened to, or during a book: an answer never talks into another app
    mutating func noteSoundBack() { if waitsForSound, !callSeen { soundIsBack = true } }

    func step(callInProgress: Bool, now: Date) -> Step {
        let age = now.timeIntervalSince(startedAt)
        if answered { return .release }
        if callInProgress { return .wait }
        guard callSeen else {
            if soundIsBack { return .resume }
            return age < (waitsForSound ? Self.listeningReturnsWithin : Self.callAppearsWithin) ? .wait : .release
        }
        return age < Self.maxAge ? .resume : .release
    }
}

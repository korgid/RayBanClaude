import Foundation
import UIKit

/// How the app talks to Claude.
enum ConnectionMode: String, Codable, CaseIterable, Identifiable {
    /// Claude Code + Channel on the PC – free with the Claude subscription, all MCP tools and skills
    case channel
    /// Standalone gateway server on the PC with an Anthropic API key (pay per use)
    case gateway
    /// No PC: the iPhone calls the Claude API directly (your own API key, pay per question)
    case direct

    var id: String { rawValue }

    var label: String {
        switch self {
        case .channel: return tr("PC: Claude Code (free)", "PC: Claude Code (무료)")
        case .gateway: return tr("PC: Gateway (API-Key)", "PC: 게이트웨이 (API 키)")
        case .direct: return tr("No PC (API key)", "PC 없이 (API 키)")
        }
    }

    var usesPC: Bool { self != .direct }
}

/// Light or dark interface.
enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    /// Follow the iPhone (which can switch by time of day itself)
    case system
    /// Light during the day, dark at night – the times are set in the app
    case schedule
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return tr("Same as iPhone", "아이폰 설정 따르기")
        case .schedule: return tr("By time of day", "시간에 따라 전환")
        case .light: return tr("Always light", "항상 밝게")
        case .dark: return tr("Always dark", "항상 어둡게")
        }
    }
}

struct ClaudeConfig: Codable, Equatable {
    var gatewayHost: String = ""
    /// PC address for when you are away (Tailscale) – the app tries it when the home Wi-Fi is not available
    var remoteHost: String = ""
    var gatewayPort: Int = ClaudeConfig.defaultPort
    /// This build has no PC: the iPhone always talks to the Claude API directly.
    var connectionMode: ConnectionMode = .direct
    var videoFrameInterval: TimeInterval = 1.0
    var videoJPEGQuality: Double = 0.85
    var speechPauseThreshold: TimeInterval = ClaudeConfig.defaultSpeechPause
    var elevenLabsVoiceId: String = "XB0fDUnXU5powFXDhCwa" // Charlotte (multilingual)
    /// Language for speech recognition and voice, e.g. "de-DE"
    var speechLanguage: String = ClaudeConfig.defaultLanguage
    /// Chosen iPhone system voice identifier (empty = best installed voice for the language)
    var systemVoiceId: String = ""
    /// The app's own voice (Supertonic, on the iPhone) instead of the iPhone's, for Korean
    var naturalVoice: Bool = true
    /// Also for the interpretation in a meeting: more natural, but each sentence begins later
    var naturalVoiceInterprets: Bool = false
    /// Automatically listen again after Claude's reply (hands-free with the glasses)
    var autoListen: Bool = true
    /// Wake word "Hey Claude" / "Claudi" – the app waits hands-free for you
    var wakeWordEnabled: Bool = false
    /// No PC: model for the direct Claude API
    var directModel: String = DirectClaudeClient.defaultModel
    /// PC unreachable → automatically ask directly (only with an API key)
    var directFallback: Bool = false
    /// Web search in direct mode (weather, opening hours …; costs extra per search)
    var webSearchEnabled: Bool = true
    /// Memory: Claude remembers what you tell it about yourself (stored only on this iPhone)
    var memoryEnabled: Bool = true
    /// Pocket mode: listen for "Hey Claude" even when the iPhone is locked (like Meta AI)
    var listenWhenLocked: Bool = true
    /// Don't auto-lock the display while the app is open (uses more battery)
    var keepScreenOn: Bool = false
    /// Glasses gestures: double tap = listen, capture button = "What do you see?" (keeps the session open).
    /// Off by default – experimental until tested on real glasses.
    var glassesGestures: Bool = false
    /// "Hey Meta, open the Minja app" opens this app (experimental at Meta). Holds neither microphone nor camera.
    var metaLaunch: Bool = true
    /// Keep the conversation open after an answer: ask follow-ups without saying "Hey Claude" again
    var conversationMode: Bool = true
    /// Cut in while Claude is speaking: your voice stops the answer and the app listens
    var bargeIn: Bool = true
    /// Power save: stop the microphone, camera and wake-word listening until the user taps to wake
    var powerSave: Bool = false
    /// How many seconds the app waits for the first word: after being called, and after an answer
    var listenWait: TimeInterval = ListeningWait.standard
    /// Go on listening also after a route or YouTube was started (iPhone microphone, beside the other app's sound)
    var listenBeside: Bool = true
    /// Reading aide: whose words the explanations use, minutes from one round to the next, pictures in one round
    var readingMode: ReadingMode = .standard
    var readingLevel: ReadingLevel = .standard
    /// Only the voice that reads the book and its explanations, not notices and not the interpretation
    var readingSpeed: ReadingSpeed = .normal
    var readingGap: ReadingGap = .medium
    /// After the place of an explanation was named
    var readingPlaceRest: ReadingPlaceRest = .medium
    var readingPace: ReadingPace { ReadingPace(speed: readingSpeed, gap: readingGap, voice: voiceBook) }
    /// Explanations have to be thought about while they are heard: slower than the book unless changed
    var readingNoteRate: ReadingSpeed = .slow
    var readingNotePace: ReadingPace { ReadingPace(speed: readingNoteRate, gap: readingGap, voice: voiceExplain) }
    /// What the user said or asked is answered as slowly as it is explained
    var readingAnswerPace: ReadingPace { readingNotePace.said(by: voiceAnswer) }
    /// Questions and notices in between
    var readingNoticePace: ReadingPace { readingPace.said(by: voiceNotice) }
    /// Which of the two voices has which part (user, 2027-01-01)
    var voiceBook: ReadingVoice = .woman
    var voiceExplain: ReadingVoice = .man
    var voiceAnswer: ReadingVoice = .woman
    var voiceNotice: ReadingVoice = .woman
    /// The place of an explanation never faster than the explanation
    var readingPlacePace: ReadingPace { ReadingPace(speed: readingNoteRate.forPlaces, gap: readingGap, voice: voiceExplain) }
    func readingPace(for piece: ReadingPiece) -> ReadingPace { piece.isNote ? readingNotePace : readingPace }
    /// What is explained, and whether each page ends with what the author says on it
    var readingFields: Set<ReadingField> = Set(ReadingField.allCases)
    /// The fields were stored when pronouns existed already; before, they are switched on once (the user asked for them)
    private var readingKnowsPronouns = true
    var readingGist: Bool = true
    /// "어떤 뜻일 것 같으세요?" before an explanation
    var readingGuess: ReadingGuess = .off
    /// A broken sentence is first mended by the user
    var readingMends: Bool = false
    /// What was read is recalled at the end and some days later. On unless switched off: whoever uses the app is to get better (user, 2027-01-02)
    var readingGrowth: ReadingGrowth = .light
    /// What the question before an explanation really is
    var readingAsks: ReadingGuess { readingGrowth.guess(chosen: readingGuess) }
    /// Reading aloud: when the explanations come
    var readingNotes: ReadingNotes = .between
    /// "전체 읽기만" is the one way without them
    var readingExplains: Bool { readingMode != .aloud || readingNotes != .none }
    var readingStyle: ReadingStyle {
        get { ReadingStyle(mode: readingMode, notes: readingNotes) }
        set {
            readingMode = newValue.mode
            readingNotes = newValue.notes ?? readingNotes
        }
    }
    var readingMinutes: Int = ReadingPlanner.standardMinutes
    /// "설명만": minutes from the picture to its explanation
    var readingDelay = 0
    var readingPhotos: Int = ReadingPlanner.standardPhotos
    /// Reading aloud: one picture, because every further one makes the wait before the first sentence longer
    var readingAloudPhotos: Int = ReadingPlanner.standardPhotosAloud
    /// Which picture of the glasses is read, and what can be tuned about it
    var readingPictures: ReadingPictures = .automatic
    var readingSmallPhotos: Int = ReadingPlanner.standardSmallPhotos
    /// Seconds to wait for a sharp picture
    var readingTransfer: Int = ReadingPlanner.standardTransfer
    /// The sharp picture is compressed as much as possible: arrives sooner, very small print may suffer
    var readingCompresses: Bool = false
    /// Shadows are taken off the page before it is read
    var readingEvensLight: Bool = true
    /// The iPhone's microphone hears on while a book is read or explained, and what is said is done
    var readingHears: Bool = true
    /// Seconds without a talk after which the microphone goes off; 0 = only when the reading ends
    var readingHearsFor: Int = HearingLimit.standard
    /// Sound and notes of a reading are kept as files
    var readingKeeps: Bool = true
    /// Earphone buttons and the lock screen control the reading; the sound does not mix with other apps then
    var readingButtons: Bool = false
    /// Reading aloud: seconds before a picture, to open the book or to turn the page
    var readingWait: Int = ReadingPlanner.standardWait
    /// The more careful model reads the pages; off = the cheapest one
    var readingCareful: Bool = true
    /// Cost guard: this month's limit in USD. Starts at 50 every month; the user can raise it by voice in
    /// steps of 10 up to 80 (see CostTracker) – it is not edited in Settings.
    var monthlyBudgetUSD: Double = CostTracker.baseLimitUSD
    /// Cost guard: once the budget is used up, answer with the cheapest model for the rest of the month
    var costSaver: Bool = true

    /// Conversations are held in the official Claude app (its own voice); this app only carries out functions.
    /// Off = as before: this app also answers questions itself, with the iPhone voice.
    var talkInClaude: Bool = true
    /// The user's shortcut that starts the conversation in the Claude app
    var talkShortcut: String = CallNames.defaultClaude
    /// What the user calls this app
    var ownName: String = CallNames.defaultOwn
    /// The names before the last change: the shortcuts may still be called that
    var formerTalkShortcut: String = TalkHandoff.formerShortcut
    var formerOwnName: String = "기능듣기"
    var callNames: CallNames { CallNames(own: ownName, claude: talkShortcut) }

    /// Light or dark interface
    var appearanceMode: AppearanceMode = .system
    /// "By time of day": the light interface starts at this minute of the day (07:00) …
    var lightFromMinutes: Int = 7 * 60
    /// … and the dark one at this minute (19:00)
    var darkFromMinutes: Int = 19 * 60

    // Secrets are stored in the Keychain, not in UserDefaults
    var channelToken: String = ""
    var elevenLabsAPIKey: String = ""
    var anthropicAPIKey: String = ""
    /// Native app key of the user's own Kakao app (KakaoNavi); empty = routes open in KakaoMap
    var kakaoNativeKey: String = ""

    /// Direct mode usable? (API key present)
    var hasDirectKey: Bool { anthropicAPIKey.hasPrefix("sk-ant-") && anthropicAPIKey.count >= 20 }

    static let defaultPort = 18790
    /// Pause after which a question counts as finished. 1.5 s cut people off while they were thinking.
    static let defaultSpeechPause: TimeInterval = 2.5
    static let supportedLanguages: [(code: String, name: String)] = [
        ("ko-KR", "한국어"),
        ("de-DE", "Deutsch"), ("de-AT", "Deutsch (Österreich)"), ("de-CH", "Deutsch (Schweiz)"),
        ("en-US", "English (US)"), ("en-GB", "English (UK)"), ("fr-FR", "French"),
        ("es-MX", "Spanish (Mexico)"), ("es-US", "Spanish (US)"), ("es-ES", "Spanish (Spain)"),("it-IT", "Italian"), ("tr-TR", "Turkish"), ("pl-PL", "Polish"),
    ]

    static var defaultLanguage: String {
        let preferred = Locale.preferredLanguages.first ?? "en-US"
        return supportedLanguages.first { preferred.hasPrefix($0.code) }?.code
            ?? supportedLanguages.first { preferred.hasPrefix(String($0.code.prefix(2))) }?.code
            ?? "en-US"
    }

    private enum FormerKeys: String, CodingKey { case readingNoteSpeed }
    private enum CodingKeys: String, CodingKey {
        case gatewayHost, remoteHost, gatewayPort, connectionMode, videoFrameInterval, videoJPEGQuality
        case speechPauseThreshold, elevenLabsVoiceId, speechLanguage, systemVoiceId, autoListen, wakeWordEnabled
        case naturalVoice, naturalVoiceInterprets
        case directModel, directFallback, webSearchEnabled, memoryEnabled, listenWhenLocked, keepScreenOn
        case glassesGestures, metaLaunch, conversationMode, listenWait, listenBeside, powerSave, monthlyBudgetUSD, costSaver, bargeIn
        case appearanceMode, lightFromMinutes, darkFromMinutes, talkInClaude, talkShortcut
        case readingMode, readingLevel, readingSpeed, readingGap, readingNotes, readingMinutes, readingDelay, readingPhotos, readingAloudPhotos, readingKeeps, readingButtons, readingWait, readingCareful, readingPictures, readingSmallPhotos, readingTransfer, readingCompresses, readingEvensLight, readingHears, readingHearsFor, readingPlaceRest, readingNoteRate, readingFields, readingKnowsPronouns, readingGist, readingGuess, readingMends, readingGrowth
        case voiceBook, voiceExplain, voiceAnswer, voiceNotice
        case ownName, formerTalkShortcut, formerOwnName
    }

    var isConfigured: Bool { baseURL != nil && !channelToken.isEmpty }

    // MARK: - Light and dark

    /// "By time of day": is the dark interface due at this minute of the day (0 ..< 1440)?
    /// The dark span may run over midnight (19:00 → 07:00); equal times mean light all day.
    static func isDark(atMinute minute: Int, lightFrom: Int, darkFrom: Int) -> Bool {
        if lightFrom == darkFrom { return false }
        if lightFrom < darkFrom { return !(lightFrom..<darkFrom).contains(minute) }
        return (darkFrom..<lightFrom).contains(minute)
    }

    /// Interface style for the chosen mode; `.unspecified` follows the iPhone
    func interfaceStyle(at date: Date) -> UIUserInterfaceStyle {
        switch appearanceMode {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        case .schedule:
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            return Self.isDark(atMinute: minute, lightFrom: lightFromMinutes, darkFrom: darkFromMinutes) ? .dark : .light
        }
    }

    // MARK: - URLs (never force-unwrapped – invalid input must not crash)

    private func url(scheme: String, path: String) -> URL? {
        let host = gatewayHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, (1...65535).contains(gatewayPort) else { return nil }
        var comps = URLComponents()
        comps.scheme = scheme
        comps.host = host
        comps.port = gatewayPort
        comps.path = path
        return comps.url
    }

    var baseURL: URL? { url(scheme: "http", path: "") }
    var wsURL: URL? { url(scheme: "ws", path: "/ws") }
    var chatURL: URL? { url(scheme: "http", path: "/chat") }
    var healthURL: URL? { url(scheme: "http", path: "/health") }
    var uploadURL: URL? { url(scheme: "http", path: "/upload") }
    /// Endpoint that requires a valid token – used to test pairing
    var authCheckURL: URL? {
        url(scheme: "http", path: connectionMode == .channel ? "/api/status" : "/health/details")
    }

    func fileURL(_ path: String) -> URL? {
        guard path.hasPrefix("/files/") else { return nil }
        return url(scheme: "http", path: path)
    }

    /// The same settings, but with a different PC address (Wi-Fi or Tailscale)
    func using(host: String) -> ClaudeConfig {
        guard !host.isEmpty else { return self }
        var copy = self
        copy.gatewayHost = host
        return copy
    }

    /// Is a second address (Tailscale) stored for when you are away?
    var hasRemoteHost: Bool {
        let remote = remoteHost.trimmingCharacters(in: .whitespacesAndNewlines)
        return !remote.isEmpty && remote != gatewayHost.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Saving / Loading

    private static let storageKey = "RayBanClaudeConfig"

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
        KeychainStore.set(channelToken, for: .channelToken)
        KeychainStore.set(elevenLabsAPIKey, for: .elevenLabsAPIKey)
        KeychainStore.set(anthropicAPIKey, for: .anthropicAPIKey)
        KeychainStore.set(kakaoNativeKey, for: .kakaoNativeKey)
    }

    /// Changed in Settings on a copy: only what was changed there replaces the running values
    func taking(changesFrom base: ClaudeConfig, to draft: ClaudeConfig) -> ClaudeConfig {
        guard var merged = ThreeWay.merged(draft: draft, base: base, live: self) else { return draft }
        // Secrets are not part of what is written as JSON
        func secret(_ path: KeyPath<ClaudeConfig, String>) -> String { draft[keyPath: path] == base[keyPath: path] ? self[keyPath: path] : draft[keyPath: path] }
        merged.channelToken = secret(\.channelToken)
        merged.elevenLabsAPIKey = secret(\.elevenLabsAPIKey)
        merged.anthropicAPIKey = secret(\.anthropicAPIKey)
        merged.kakaoNativeKey = secret(\.kakaoNativeKey)
        return merged
    }

    private static let sonnetDefaultKey = "sonnetDefaultApplied"
    private static let onDemandDefaultKey = "onDemandDefaultApplied"
    private static let longerPauseKey = "longerSpeechPauseApplied"
    private static let budgetRuleKey = "budgetRule50Applied"

    /// The settings as they are, without writing anything (safe while the iPhone is locked)
    static func peek() -> ClaudeConfig {
        var config = UserDefaults.standard.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(ClaudeConfig.self, from: $0) } ?? ClaudeConfig()
        config.anthropicAPIKey = KeychainStore.get(.anthropicAPIKey)
        return config
    }

    static func load() -> ClaudeConfig {
        var config = UserDefaults.standard.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode(ClaudeConfig.self, from: $0) } ?? ClaudeConfig()
        config.channelToken = KeychainStore.get(.channelToken)
        config.elevenLabsAPIKey = KeychainStore.get(.elevenLabsAPIKey)
        config.anthropicAPIKey = KeychainStore.get(.anthropicAPIKey)
        config.kakaoNativeKey = KeychainStore.get(.kakaoNativeKey)
        // One time: Sonnet became the default model – also for installations that still had the old default stored
        if !UserDefaults.standard.bool(forKey: sonnetDefaultKey) {
            config.directModel = DirectClaudeClient.defaultModel
            config.save()
            UserDefaults.standard.set(true, forKey: sonnetDefaultKey)
        }
        // One time: "only when called" became the default (no clash with Meta's own functions) and the
        // glasses gestures were removed – also for installations that still had the old values stored
        if !UserDefaults.standard.bool(forKey: onDemandDefaultKey) {
            config.wakeWordEnabled = false
            config.glassesGestures = false
            config.save()
            UserDefaults.standard.set(true, forKey: onDemandDefaultKey)
        }
        // One time: the monthly limit became 50 USD (raised by voice up to 80) – also for installations
        // that still had the old budget stored
        if !UserDefaults.standard.bool(forKey: budgetRuleKey) {
            config.monthlyBudgetUSD = CostTracker.baseLimitUSD
            config.save()
            UserDefaults.standard.set(true, forKey: budgetRuleKey)
        }
        // One time: the pause became longer – also for installations that still had the short one stored
        if !UserDefaults.standard.bool(forKey: longerPauseKey) {
            config.speechPauseThreshold = max(config.speechPauseThreshold, defaultSpeechPause)
            config.save()
            UserDefaults.standard.set(true, forKey: longerPauseKey)
        }
        // Always listening was removed: the app is only called by Back Tap or Siri (no clash with Meta's functions)
        config.wakeWordEnabled = false
        config.monthlyBudgetUSD = min(max(config.monthlyBudgetUSD, CostTracker.baseLimitUSD), CostTracker.hardLimitUSD)
        return config
    }
}

extension ClaudeConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = ClaudeConfig()
        gatewayHost = try c.decodeIfPresent(String.self, forKey: .gatewayHost) ?? defaults.gatewayHost
        remoteHost = try c.decodeIfPresent(String.self, forKey: .remoteHost) ?? defaults.remoteHost
        gatewayPort = try c.decodeIfPresent(Int.self, forKey: .gatewayPort) ?? defaults.gatewayPort
        // PC modes were removed – settings saved by older builds (channel/gateway) are moved to direct mode
        connectionMode = .direct
        videoFrameInterval = try c.decodeIfPresent(TimeInterval.self, forKey: .videoFrameInterval) ?? defaults.videoFrameInterval
        videoJPEGQuality = try c.decodeIfPresent(Double.self, forKey: .videoJPEGQuality) ?? defaults.videoJPEGQuality
        speechPauseThreshold = try c.decodeIfPresent(TimeInterval.self, forKey: .speechPauseThreshold) ?? defaults.speechPauseThreshold
        elevenLabsVoiceId = try c.decodeIfPresent(String.self, forKey: .elevenLabsVoiceId) ?? defaults.elevenLabsVoiceId
        speechLanguage = try c.decodeIfPresent(String.self, forKey: .speechLanguage) ?? defaults.speechLanguage
        systemVoiceId = try c.decodeIfPresent(String.self, forKey: .systemVoiceId) ?? defaults.systemVoiceId
        naturalVoice = try c.decodeIfPresent(Bool.self, forKey: .naturalVoice) ?? defaults.naturalVoice
        naturalVoiceInterprets = try c.decodeIfPresent(Bool.self, forKey: .naturalVoiceInterprets) ?? defaults.naturalVoiceInterprets
        autoListen = try c.decodeIfPresent(Bool.self, forKey: .autoListen) ?? defaults.autoListen
        wakeWordEnabled = try c.decodeIfPresent(Bool.self, forKey: .wakeWordEnabled) ?? defaults.wakeWordEnabled
        directModel = try c.decodeIfPresent(String.self, forKey: .directModel) ?? defaults.directModel
        directFallback = try c.decodeIfPresent(Bool.self, forKey: .directFallback) ?? defaults.directFallback
        webSearchEnabled = try c.decodeIfPresent(Bool.self, forKey: .webSearchEnabled) ?? defaults.webSearchEnabled
        memoryEnabled = try c.decodeIfPresent(Bool.self, forKey: .memoryEnabled) ?? defaults.memoryEnabled
        listenWhenLocked = try c.decodeIfPresent(Bool.self, forKey: .listenWhenLocked) ?? defaults.listenWhenLocked
        keepScreenOn = try c.decodeIfPresent(Bool.self, forKey: .keepScreenOn) ?? defaults.keepScreenOn
        metaLaunch = try c.decodeIfPresent(Bool.self, forKey: .metaLaunch) ?? defaults.metaLaunch
        glassesGestures = try c.decodeIfPresent(Bool.self, forKey: .glassesGestures) ?? defaults.glassesGestures
        conversationMode = try c.decodeIfPresent(Bool.self, forKey: .conversationMode) ?? defaults.conversationMode
        bargeIn = try c.decodeIfPresent(Bool.self, forKey: .bargeIn) ?? defaults.bargeIn
        listenWait = ListeningWait.offered(try c.decodeIfPresent(TimeInterval.self, forKey: .listenWait))
        listenBeside = try c.decodeIfPresent(Bool.self, forKey: .listenBeside) ?? defaults.listenBeside
        powerSave = try c.decodeIfPresent(Bool.self, forKey: .powerSave) ?? defaults.powerSave
        monthlyBudgetUSD = try c.decodeIfPresent(Double.self, forKey: .monthlyBudgetUSD) ?? defaults.monthlyBudgetUSD
        costSaver = try c.decodeIfPresent(Bool.self, forKey: .costSaver) ?? defaults.costSaver
        appearanceMode = (try? c.decodeIfPresent(AppearanceMode.self, forKey: .appearanceMode)) ?? defaults.appearanceMode
        talkInClaude = try c.decodeIfPresent(Bool.self, forKey: .talkInClaude) ?? defaults.talkInClaude
        // Without its other functions the app has nothing to hold a conversation with
        if AppFeatures.essentialsOnly { talkInClaude = true }
        let storedShortcut = try c.decodeIfPresent(String.self, forKey: .talkShortcut)
        let storedOwn = try c.decodeIfPresent(String.self, forKey: .ownName)
        // Without a name for this app the settings come from a version before the names
        talkShortcut = storedOwn == nil ? TalkHandoff.currentName(stored: storedShortcut) : storedShortcut ?? defaults.talkShortcut
        ownName = storedOwn ?? defaults.ownName
        formerTalkShortcut = try c.decodeIfPresent(String.self, forKey: .formerTalkShortcut) ?? defaults.formerTalkShortcut
        formerOwnName = try c.decodeIfPresent(String.self, forKey: .formerOwnName) ?? defaults.formerOwnName
        readingMode = (try? c.decodeIfPresent(ReadingMode.self, forKey: .readingMode)) ?? defaults.readingMode
        readingLevel = (try? c.decodeIfPresent(ReadingLevel.self, forKey: .readingLevel)) ?? defaults.readingLevel
        readingSpeed = (try? c.decodeIfPresent(ReadingSpeed.self, forKey: .readingSpeed)) ?? defaults.readingSpeed
        readingPlaceRest = (try? c.decodeIfPresent(ReadingPlaceRest.self, forKey: .readingPlaceRest)) ?? defaults.readingPlaceRest
        if let rate = try? c.decodeIfPresent(ReadingSpeed.self, forKey: .readingNoteRate) {
            readingNoteRate = rate
        } else {
            // Chosen before: so many steps slower than the book
            let steps = (try? decoder.container(keyedBy: FormerKeys.self).decodeIfPresent(Int.self, forKey: .readingNoteSpeed)) ?? nil
            readingNoteRate = readingSpeed.slower(bySteps: steps ?? 2)
        }
        readingFields = (try? c.decodeIfPresent(Set<ReadingField>.self, forKey: .readingFields)) ?? defaults.readingFields
        if (try? c.decodeIfPresent(Bool.self, forKey: .readingKnowsPronouns)) != true { readingFields.insert(.reference) }
        readingGuess = (try? c.decodeIfPresent(ReadingGuess.self, forKey: .readingGuess)) ?? defaults.readingGuess
        readingMends = (try? c.decodeIfPresent(Bool.self, forKey: .readingMends)) ?? defaults.readingMends
        readingGrowth = (try? c.decodeIfPresent(ReadingGrowth.self, forKey: .readingGrowth)) ?? defaults.readingGrowth
        voiceBook = (try? c.decodeIfPresent(ReadingVoice.self, forKey: .voiceBook)) ?? defaults.voiceBook
        voiceExplain = (try? c.decodeIfPresent(ReadingVoice.self, forKey: .voiceExplain)) ?? defaults.voiceExplain
        voiceAnswer = (try? c.decodeIfPresent(ReadingVoice.self, forKey: .voiceAnswer)) ?? defaults.voiceAnswer
        voiceNotice = (try? c.decodeIfPresent(ReadingVoice.self, forKey: .voiceNotice)) ?? defaults.voiceNotice
        readingGist = (try? c.decodeIfPresent(Bool.self, forKey: .readingGist)) ?? defaults.readingGist
        readingGap = (try? c.decodeIfPresent(ReadingGap.self, forKey: .readingGap)) ?? defaults.readingGap
        readingNotes = (try? c.decodeIfPresent(ReadingNotes.self, forKey: .readingNotes)) ?? defaults.readingNotes
        readingMinutes = ReadingPlanner.offeredMinutes(try c.decodeIfPresent(Int.self, forKey: .readingMinutes))
        readingDelay = ReadingPlanner.offeredDelay(try? c.decodeIfPresent(Int.self, forKey: .readingDelay))
        readingPhotos = ReadingPlanner.offeredPhotos(try c.decodeIfPresent(Int.self, forKey: .readingPhotos))
        readingAloudPhotos = ReadingPlanner.offeredPhotos(try c.decodeIfPresent(Int.self, forKey: .readingAloudPhotos), standard: ReadingPlanner.standardPhotosAloud)
        readingButtons = (try? c.decodeIfPresent(Bool.self, forKey: .readingButtons)) ?? defaults.readingButtons
        readingKeeps = try c.decodeIfPresent(Bool.self, forKey: .readingKeeps) ?? defaults.readingKeeps
        readingWait = ReadingPlanner.offeredWait(try c.decodeIfPresent(Int.self, forKey: .readingWait))
        readingCareful = try c.decodeIfPresent(Bool.self, forKey: .readingCareful) ?? defaults.readingCareful
        readingPictures = (try? c.decodeIfPresent(ReadingPictures.self, forKey: .readingPictures)) ?? defaults.readingPictures
        readingSmallPhotos = ReadingPlanner.offeredSmallPhotos(try c.decodeIfPresent(Int.self, forKey: .readingSmallPhotos))
        readingTransfer = ReadingPlanner.offeredTransfer(try c.decodeIfPresent(Int.self, forKey: .readingTransfer))
        readingCompresses = try c.decodeIfPresent(Bool.self, forKey: .readingCompresses) ?? defaults.readingCompresses
        readingEvensLight = try c.decodeIfPresent(Bool.self, forKey: .readingEvensLight) ?? defaults.readingEvensLight
        readingHears = try c.decodeIfPresent(Bool.self, forKey: .readingHears) ?? defaults.readingHears
        readingHearsFor = HearingLimit.offered(try c.decodeIfPresent(Int.self, forKey: .readingHearsFor))
        lightFromMinutes = try c.decodeIfPresent(Int.self, forKey: .lightFromMinutes) ?? defaults.lightFromMinutes
        darkFromMinutes = try c.decodeIfPresent(Int.self, forKey: .darkFromMinutes) ?? defaults.darkFromMinutes
    }
}

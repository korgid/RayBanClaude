import Foundation

/// Where the battery goes during a reading. An iPhone tells no app how much a part of it uses; how long each was on, and how much
/// the app has computed, shows where to look. Checked before every build (ios/Checks/Reading).
struct ReadingEnergy {
    private let startedAt: Date
    private let battery: Int?
    private let computedBefore: TimeInterval
    private var microphone: TimeInterval = 0
    private var camera: TimeInterval = 0
    private var screen: TimeInterval = 0
    private var voice: TimeInterval = 0
    /// Shorter readings say nothing
    private static let shortest: TimeInterval = 5 * 60

    init(startedAt: Date, battery: Int?, computed: TimeInterval = ReadingEnergy.computed) {
        self.startedAt = startedAt
        self.battery = battery
        computedBefore = computed
    }

    mutating func add(_ seconds: TimeInterval, microphone: Bool, camera: Bool, screen: Bool, voice: Bool) {
        guard seconds > 0 else { return }
        if microphone { self.microphone += seconds }
        if camera { self.camera += seconds }
        if screen { self.screen += seconds }
        if voice { self.voice += seconds }
    }

    func line(at now: Date, battery left: Int?, computed: TimeInterval = ReadingEnergy.computed) -> (english: String, korean: String)? {
        let whole = now.timeIntervalSince(startedAt)
        guard whole >= Self.shortest else { return nil }
        func minutes(_ seconds: TimeInterval) -> Int { Int((seconds / 60).rounded()) }
        let level = battery.flatMap { from in left.map { "\(from)% → \($0)%" } } ?? "?"
        let work = max(0, computed - computedBefore)
        return ("🔋 iPhone \(level) in \(minutes(whole)) min · screen \(minutes(screen)) · microphone \(minutes(microphone)) · iPhone camera \(minutes(camera)) · speaking \(minutes(voice)) · computing \(minutes(work)) min",
                "🔋 아이폰 배터리 \(level), \(minutes(whole))분 동안 · 화면 \(minutes(screen))분 · 마이크 \(minutes(microphone))분 · 아이폰 카메라 \(minutes(camera))분 · 말하기 \(minutes(voice))분 · 계산 \(minutes(work))분")
    }

    /// Seconds of processor time this app has used so far
    static var computed: TimeInterval {
        // POSIX: a millionth of a second, on every system
        TimeInterval(clock()) / 1_000_000
    }
}

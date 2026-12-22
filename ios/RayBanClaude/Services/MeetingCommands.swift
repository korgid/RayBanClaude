import Foundation

/// During a meeting the iPhone microphone hears the whole room – other people, a video, a loudspeaker. Something that
/// merely sounds like the wake word must never end the meeting: it ends only when the words say so themselves.
enum MeetingCommands {
    private static let meetingWords = ["회의", "미팅", "브리핑", "듣기", "meeting", "briefing"]
    private static let stopWords = ["종료", "끝", "그만", "중지", "멈춰", "멈춤", "정지", "꺼", "마쳐", "마칠", "stop", "end", "finish", "quit"]

    /// "회의듣기 종료", "회의 끝내 줘", "브리핑 그만", "stop the meeting" – a meeting word and a stop word, in a short command.
    /// A long sentence that happens to contain both is talk, not a command.
    static func asksToStop(_ text: String) -> Bool {
        let compact = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !compact.isEmpty, compact.count <= maxCommandLetters else { return false }
        return meetingWords.contains { compact.contains($0) } && stopWords.contains { compact.contains($0) }
    }

    private static let maxCommandLetters = 20
}

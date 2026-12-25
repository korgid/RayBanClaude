import Foundation

/// Is a picture meant that is already on the iPhone, not a new one from the glasses? Judgement only, checked before every
/// build (ios/Checks/LatestPhoto). The app looks at that picture itself: the Claude app's shortcut action "사진 분석" has no
/// field for a photo (seen on the user's iPhone, 2026-12-25), so nothing can be handed to it.
enum LatestPhoto {
    /// What the shortcut "사진분석" asks for
    static let request = "최근 사진 분석해 줘"

    /// The shortcut's own name, said to this app
    private static let bareCommands: Set<String> = ["사진분석", "사진분석해", "사진분석해줘", "사진분석해줘요", "사진분석해주세요", "사진분석시작"]
    private static let latestWords = ["최근사진", "최근찍은", "최근에찍은", "마지막사진", "마지막으로찍은", "마지막에찍은", "찍어둔사진", "찍어놓은사진", "latestphoto", "lastphoto"]

    static func asksForLatest(_ text: String) -> Bool {
        let words = String(text.lowercased().filter { $0.isLetter || $0.isNumber })
        return bareCommands.contains(words) || latestWords.contains { words.contains($0) }
    }
}

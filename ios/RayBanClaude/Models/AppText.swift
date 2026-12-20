import Foundation

/// App texts in two languages. The interface follows the speech language chosen in Settings
/// (Korean by default); `SessionViewModel` keeps `korean` up to date.
enum AppText {
    static var korean = true
}

/// The English or the Korean wording, depending on the app language.
func tr(_ english: String, _ korean: String) -> String {
    AppText.korean ? korean : english
}

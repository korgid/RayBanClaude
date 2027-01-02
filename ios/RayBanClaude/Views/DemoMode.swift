import Foundation

/// Demo mode for screenshots (simulator without camera, PC and glasses).
/// Start with the argument `-demo`, optionally with one of the others.
enum DemoMode {
    private static let arguments = ProcessInfo.processInfo.arguments

    static var isActive: Bool { arguments.contains("-demo") }
    static var showSettings: Bool { isActive && arguments.contains("-demoSettings") }
    /// The page of the settings that is opened, e.g. `-demoSettings -demoSettingsPage reading`
    static var settingsPath: [SettingsPage] {
        guard showSettings, let at = arguments.firstIndex(of: "-demoSettingsPage"), arguments.indices.contains(at + 1) else { return [] }
        return arguments[at + 1].split(separator: ",").compactMap { SettingsPage(rawValue: String($0)) }
    }
    /// Unfolded in the list of the settings, e.g. `-demoSettingsOpen reading`
    static var settingsOpen: SettingsPage? {
        guard showSettings, let at = arguments.firstIndex(of: "-demoSettingsOpen"), arguments.indices.contains(at + 1) else { return nil }
        return SettingsPage(rawValue: arguments[at + 1])
    }
    static var showConfirmation: Bool { isActive && arguments.contains("-demoConfirm") }
    /// First screen without a conversation
    static var showEmpty: Bool { isActive && arguments.contains("-demoEmpty") }
    static var showMenu: Bool { isActive && arguments.contains("-demoMenu") }
    static var showMeeting: Bool { isActive && arguments.contains("-demoMeeting") }
    /// The menu with meeting listening, photos and YouTube unfolded instead of the directions
    static var showOtherGroups: Bool { isActive && arguments.contains("-demoMenuOthers") }
    /// The page where YouTube playlists are registered
    static var showPlaylists: Bool { isActive && arguments.contains("-demoPlaylists") }
    /// A route by voice that opened KakaoMap
    static var showRoute: Bool { isActive && arguments.contains("-demoRoute") }
    /// The latest photo looked at through the shortcut
    static var showLatestPhoto: Bool { isActive && arguments.contains("-demoLatestPhoto") }
    /// Listening on the other Bluetooth device
    static var showOtherDevice: Bool { isActive && arguments.contains("-demoOtherDevice") }
    /// Really fetches the models: the only way to see iOS's own download at work without an iPhone
    static var fetchesEngines: Bool { isActive && arguments.contains("-demoEngines") }
    /// A book is being read, three pages photographed in advance
    static var showReading: Bool { isActive && arguments.contains("-demoReading") }
    /// The same with all buttons of the player
    static var showReadingOpen: Bool { isActive && arguments.contains("-demoReadingOpen") }
    /// The page with the shutter while several pages are being photographed
    static var showBookCamera: Bool { isActive && arguments.contains("-demoBookCamera") }
    /// A stretch of concentrated work, running or over
    static var showFocus: Bool { isActive && arguments.contains("-demoFocus") }
    static var showThoughts: Bool { isActive && arguments.contains("-demoThoughts") }
    /// The menu with concentrating and thinking unfolded
    static var showMenuMind: Bool { isActive && arguments.contains("-demoMenuMind") }
    static var showFocusOver: Bool { isActive && arguments.contains("-demoFocusOver") }
    /// The sentences of the page, to choose one for copying by hand (with `-demoReading`)
    static var showCopyPick: Bool { isActive && arguments.contains("-demoCopyPick") }
    /// The sentences copied so far
    static var showCopies: Bool { isActive && arguments.contains("-demoCopies") }
    static var showPowerSave: Bool { isActive && arguments.contains("-demoPowerSave") }
}

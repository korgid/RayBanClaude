import Foundation

/// Demo mode for screenshots (simulator without camera, PC and glasses).
/// Start with the argument `-demo`, optionally with one of the others.
enum DemoMode {
    private static let arguments = ProcessInfo.processInfo.arguments

    static var isActive: Bool { arguments.contains("-demo") }
    static var showSettings: Bool { isActive && arguments.contains("-demoSettings") }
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
    static var showPowerSave: Bool { isActive && arguments.contains("-demoPowerSave") }
}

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
}

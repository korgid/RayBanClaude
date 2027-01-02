import UIKit
import UserNotifications

/// Messages on the lock screen for what the app cannot say or do at the moment; a tap opens the app, and it goes on there.
/// If the user has not allowed notifications, nothing appears and everything still goes on when the app is opened.
enum AppNotices {
    private static let waitingId = "raybanclaude.waiting"
    private static let readingId = "raybanclaude.reading-paused"
    private static let focusId = "raybanclaude.focus-over"
    private static let meetingId = "raybanclaude.meeting-paused"
    /// Siri takes the sound for a few seconds, too: only a longer pause is worth a message
    private static let meetingDelay: TimeInterval = 20

    static func waiting(for what: String) {
        post(id: waitingId, title: tr("Tap to go on", "누르면 이어서 할게요"), body: what, after: nil)
    }

    static func meetingPaused() {
        post(id: meetingId, title: tr("Meeting listening has paused", "회의듣기가 멈춰 있어요"),
             body: tr("Another app or a call is using the sound. Tap to go on listening.", "다른 앱이나 전화가 소리를 쓰고 있어요. 누르면 이어서 들어요."),
             after: meetingDelay)
    }

    static func readingPaused() {
        post(id: readingId, title: tr("Reading has paused", "독서가 멈춰 있어요"),
             body: tr("Tap to go on with pictures and explanations.", "누르면 사진 찍기와 설명을 이어서 해요."), after: meetingDelay)
    }

    /// The chosen time is up. iOS rings by itself, so the app holds no sound and no microphone meanwhile
    static func focusOver(_ goal: String, minutes: Int, after delay: TimeInterval) {
        post(id: focusId, title: tr("\(minutes) minutes are over", "\(minutes)분이 지났어요"),
             body: (goal.isEmpty ? "" : "“\(goal)” · ") + tr("Finish here, or go on as long as it runs well.", "여기서 마치셔도 되고, 잘되면 더 이어 가셔도 돼요."), after: max(1, delay))
    }

    static func clearFocus() { clear(focusId) }
    static func clearReading() { clear(readingId) }
    static func clearWaiting() { clear(waitingId) }
    static func clearMeeting() { clear(meetingId) }

    private static func post(id: String, title: String, body: String, after delay: TimeInterval?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = delay.map { UNTimeIntervalNotificationTrigger(timeInterval: $0, repeats: false) }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private static func clear(_ id: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}

/// Keeps the app running for the short rest of a piece of work when the iPhone is locked in the middle of it
@MainActor
final class BackgroundWork {
    private var id = UIBackgroundTaskIdentifier.invalid

    func begin() {
        guard id == .invalid else { return }
        id = UIApplication.shared.beginBackgroundTask { [weak self] in
            // iOS calls this on the main thread and suspends the app right after it
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

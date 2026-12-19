import Foundation
import UserNotifications

/// Sideloaded with a free Apple ID, the app stops opening 7 days after signing.
/// This reads the real expiry date from the provisioning profile that Sideloadly embeds
/// and warns from day 6 on – in the app and with one local notification.
enum ReinstallReminder {
    /// Free Apple ID signatures are valid for this long
    private static let signingValidity: TimeInterval = 7 * 24 * 3600
    /// Warn when this much time (or less) is left – i.e. from day 6 on
    private static let warningWindow: TimeInterval = 2 * 24 * 3600
    /// The notification fires this long before the expiry
    private static let notificationLead: TimeInterval = 24 * 3600
    private static let notificationId = "raybanclaude.reinstall"
    private static let secondsPerDay: TimeInterval = 24 * 3600

    /// When the signature expires (nil = unknown, e.g. simulator or App Store build)
    static let expiry: Date? = profileExpiry() ?? installDateExpiry()

    /// `embedded.mobileprovision` is a signed container with an XML plist inside
    private static func profileExpiry() -> Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data[start.lowerBound..<end.upperBound], format: nil),
              let dict = plist as? [String: Any] else { return nil }
        return dict["ExpirationDate"] as? Date
    }

    /// Fallback: the bundle is written at installation, shortly after signing
    private static func installDateExpiry() -> Date? {
        #if targetEnvironment(simulator)
        return nil
        #else
        guard let path = Bundle.main.executablePath,
              let created = (try? FileManager.default.attributesOfItem(atPath: path))?[.creationDate] as? Date else { return nil }
        return created.addingTimeInterval(signingValidity)
        #endif
    }

    /// Whole days left (rounded up); 0 = expires today, negative never shown (the app would not open)
    static func daysLeft(now: Date = Date()) -> Int? {
        guard let expiry else { return nil }
        return max(0, Int((expiry.timeIntervalSince(now) / secondsPerDay).rounded(.up)))
    }

    /// Warning text from day 6 on, otherwise nil
    static func warning(korean: Bool, now: Date = Date()) -> String? {
        guard let expiry, expiry.timeIntervalSince(now) <= warningWindow, let days = daysLeft(now: now) else { return nil }
        let date = expiryText(korean: korean)
        if korean {
            return days <= 1
                ? "⚠️ 앱 사용 기한이 곧 끝나요(\(date)). 오늘 PC의 Sideloadly로 다시 설치해 주세요."
                : "⚠️ 앱 사용 기한이 \(days)일 남았어요(\(date)). PC의 Sideloadly로 다시 설치해 주세요."
        }
        return days <= 1
            ? "⚠️ The app expires soon (\(date)). Reinstall it today with Sideloadly on the PC."
            : "⚠️ The app expires in \(days) days (\(date)). Reinstall it with Sideloadly on the PC."
    }

    /// Short status line for Settings
    static func status(korean: Bool, now: Date = Date()) -> String {
        guard let days = daysLeft(now: now) else { return korean ? "알 수 없음" : "Unknown" }
        let date = expiryText(korean: korean)
        return korean ? "\(days)일 남음 (\(date)까지)" : "\(days) days left (until \(date))"
    }

    private static func expiryText(korean: Bool) -> String {
        guard let expiry else { return "–" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: korean ? "ko_KR" : "en_US")
        formatter.setLocalizedDateFormatFromTemplate("MdEHm")
        return formatter.string(from: expiry)
    }

    /// One notification a day before the expiry – also reaches you when the app is closed
    static func scheduleNotification(korean: Bool) async {
        guard let expiry else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationId])
        let fireDate = expiry.addingTimeInterval(-notificationLead)
        guard fireDate > Date(), (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = korean ? "Meta Adventurer Claude 재설치 알림" : "Reinstall Meta Adventurer Claude"
        content.body = korean
            ? "내일 앱 사용 기한이 끝나요. PC의 Sideloadly로 다시 설치해 주세요."
            : "The app expires tomorrow. Reinstall it with Sideloadly on the PC."
        content.sound = .default
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger))
    }
}

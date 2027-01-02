import Foundation
import Contacts
import CoreLocation
import EventKit
import MessageUI
import Photos
import SwiftUI
import UIKit
import KakaoSDKCommon
import KakaoSDKNavi
import MapKit
import UserNotifications

// MARK: - Models

/// Action that Claude triggers on the iPhone via the `phone_action` tool
struct PhoneAction: Identifiable {
    enum Kind: String {
        case timer, alarm, cancel_timer, call, message, navigate, reminder, save_photo, location, youtube
    }

    let id: String
    let kind: Kind
    var durationSeconds: Int?
    var time: String?
    /// Reminder: day as YYYY-MM-DD
    var date: String?
    var label: String?
    var contact: String?
    var number: String?
    var text: String?
    var destination: String?
    /// navigate: "car" (default), "walk" or "transit"
    var travelMode: String?
    /// navigate: ref of a calendar entry that was read before – the place comes from the entry
    var eventRef: String?
    /// navigate: ref or id of a place saved through the Claude app (`InboxStore`)
    var savedRef: String?
    /// navigate: "kakaonavi" or "kakaomap" when the user names the app
    var navigator: String?
    /// navigate: "home" or "work" – the registered address
    var place: String?
    /// navigate: ref of a search hit of the `nearby` tool
    var placeRef: String?
    /// youtube: name of one of the user's registered playlists, as spoken
    var playlist: String?
    /// youtube playlist: start at a random video instead of the first
    var shuffle: Bool?
}

struct RunningTimer: Identifiable, Equatable {
    let id: String
    let label: String
    let fireDate: Date
    let isAlarm: Bool
}

/// Confirmation prompt before call, message or navigation (never without confirmation)
struct ActionConfirmation: Identifiable, Equatable {
    struct Option: Identifiable, Equatable {
        let id = UUID()
        let label: String
        let value: String
    }

    enum Kind: Equatable {
        case call
        case message(text: String)
        case navigate
    }

    let id = UUID()
    let askedAt = Date()
    let kind: Kind
    let title: String
    let options: [Option]

    /// Later a "네" belongs to something else; the card itself stays for a tap
    private static let answerTime: TimeInterval = 120
    var awaitsAnswer: Bool { Date().timeIntervalSince(askedAt) < Self.answerTime }

    static func == (lhs: ActionConfirmation, rhs: ActionConfirmation) -> Bool { lhs.id == rhs.id }
}

struct MessageDraft: Identifiable {
    let id = UUID()
    let recipient: String
    let text: String
}

struct ActionResult {
    let ok: Bool
    let message: String
    /// Another app now plays sound (a YouTube playlist) – this app should step back right after confirming
    var startedPlayback = false
    /// For the screen. `message` is written for Claude (English, with instructions) and never shown in Korean.
    var shown: String?

    /// The line in the conversation; nil = Claude's own answer already says it
    func line(korean: Bool) -> String? { shown ?? (korean ? nil : message) }
}

// MARK: - Execution

/// Executes phone actions. Contacts are only searched locally – phone numbers are
/// never sent to Claude, only name and type (“Mom (Mobile)”).
@MainActor
final class PhoneActionHandler: NSObject, ObservableObject {
    @Published private(set) var timers: [RunningTimer] = []
    @Published var confirmation: ActionConfirmation?
    @Published var messageDraft: MessageDraft?

    /// Asked for while the iPhone was locked. Opens by itself once it is unlocked with this app in front – the user does
    /// not touch the screen for it.
    private var waiting: (askedAt: Date, open: @MainActor () async -> ActionResult?)?

    var opensWhenUnlocked: Bool {
        guard let waiting else { return false }
        return Date().timeIntervalSince(waiting.askedAt) < WaitingRequest.lifetime
    }

    private func openWhenUnlocked(_ what: String, _ open: @escaping @MainActor () async -> ActionResult?) {
        waiting = (Date(), open)
        AppNotices.waiting(for: what)
    }

    /// - Returns: what came of it; nil when nothing was waiting (or it is too old: a route's card then stays for a tap)
    func openWaiting() async -> ActionResult? {
        guard opensWhenUnlocked, let open = waiting?.open else {
            waiting = nil
            return nil
        }
        waiting = nil
        return await open()
    }

    /// A new command counts: nothing opens by itself any more, a route's card stays
    func forgetWaiting() { waiting = nil }

    /// The card of a route, as if it had been tapped
    private func openCardWhenUnlocked(_ what: String) {
        openWhenUnlocked(what) { [weak self] in
            guard let self, let card = self.confirmation, card.kind == .navigate, let option = card.options.first else { return nil }
            self.confirmation = nil
            return await self.openRoute(chosen: option)
        }
    }

    private static var youTubeWaits: String { waits("YouTube") }

    /// Timer/alarm expired while the app is open → announce it
    var onTimerFired: ((RunningTimer) -> Void)?
    /// A route was opened from its card, or could not be opened
    var onOpenedLater: ((ActionResult) -> Void)?
    enum Neighbour { case route, video }
    /// Right before another app comes to the front with its own sound (this app is still allowed to record then)
    var beforeOpening: ((Neighbour) async -> Void)?

    private func open(_ url: URL, _ neighbour: Neighbour, options: [UIApplication.OpenExternalURLOptionsKey: Any] = [:]) async -> Bool {
        await beforeOpening?(neighbour)
        return await UIApplication.shared.open(url, options: options)
    }

    /// iOS lets only the app in front open another one
    private static func waits(_ what: String) -> String {
        let (why, when) = UIApplication.shared.isProtectedDataAvailable
            ? ("Another app is in front, so iOS lets this app open nothing right now.", "comes back to this app")
            : ("The iPhone is locked, so no other app can open yet.", "unlocks the iPhone")
        return "\(why) \(what) opens by itself as soon as the user \(when). Say exactly that in one short sentence."
    }

    private static func waitsShown(_ name: String) -> String {
        UIApplication.shared.isProtectedDataAvailable
            ? tr("Route to \(name) opens when you come back to this app", "이 앱으로 돌아오면 \(name)까지 길 안내가 열려요")
            : tr("Route to \(name) opens after unlocking", "잠금을 풀면 \(name)까지 길 안내가 열려요")
    }

    /// Returns the photo Claude just saw (or takes a new one) – for save_photo
    var latestPhoto: (() async -> Data?)?
    /// Memory for “Remember where I parked”
    weak var memory: MemoryStore?
    /// Home, work and the last search hits around them
    weak var places: PlaceStore?

    private let center = UNUserNotificationCenter.current()
    private let contactStore = CNContactStore()
    private let eventStore = EKEventStore()
    private let locator = LocationProvider()
    let calendar = CalendarStore()
    /// Places and tasks the user told the Claude app
    let inbox = InboxStore()
    /// Native app key of the user's own Kakao app – KakaoNavi only opens a route for a registered app (empty = KakaoMap)
    var kakaoKey = ""
    private var fallbackTasks: [String: Task<Void, Never>] = [:]
    private static let idPrefix = "raybanclaude.timer."

    override init() {
        super.init()
        center.delegate = self
        Task { await refreshTimers() }
    }

    func handle(_ action: PhoneAction) async -> ActionResult {
        switch action.kind {
        case .timer:
            guard let seconds = action.durationSeconds, seconds > 0 else { return ActionResult(ok: false, message: "Duration missing") }
            return await schedule(label: action.label ?? tr("Timer", "타이머"), fireDate: Date().addingTimeInterval(TimeInterval(seconds)),
                                  trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false),
                                  isAlarm: false)
        case .alarm:
            guard let next = Self.nextOccurrence(of: action.time) else {
                return ActionResult(ok: false, message: "Time not understood")
            }
            return await schedule(label: action.label ?? tr("Alarm", "알람"), fireDate: next.date,
                                  trigger: UNCalendarNotificationTrigger(dateMatching: next.components, repeats: false),
                                  isAlarm: true)
        case .cancel_timer:
            return await cancelTimers(matching: action.label)
        case .call:
            return await prepareContactAction(action, kind: .call, verb: "Call")
        case .message:
            guard let text = action.text, !text.isEmpty else { return ActionResult(ok: false, message: "Message text missing") }
            return await prepareContactAction(action, kind: .message(text: text), verb: "Message")
        case .navigate:
            // A newer destination counts: a "네" or a tap must not open the one that was waiting before
            if confirmation?.kind == .navigate { confirmation = nil }
            waiting = nil
            pendingRoute = nil
            let travel = TravelMode(rawValue: action.travelMode ?? "") ?? .car
            if let ref = action.eventRef, !ref.isEmpty {
                return await navigateToEvent(ref: ref, travel: travel, navigator: action.navigator)
            }
            if let ref = action.savedRef, !ref.isEmpty {
                return await navigateToSaved(ref: ref, travel: travel, navigator: action.navigator)
            }
            if let ref = action.placeRef, !ref.isEmpty {
                return await navigateToHit(ref: ref, travel: travel, navigator: action.navigator)
            }
            if let kind = action.place.flatMap(PlacePlanner.Kind.init(rawValue:)) ?? action.destination.flatMap(PlacePlanner.kind(named:)) {
                return await navigate(toRegistered: kind, travel: travel, navigator: action.navigator)
            }
            guard let destination = action.destination, !destination.isEmpty else {
                return ActionResult(ok: false, message: "Destination missing")
            }
            if wantsNavi(action.navigator, travel) {
                return await navigate(to: RouteTarget(name: destination, search: destination, address: nil, coordinate: nil), travel: travel, navi: true)
            }
            pendingRoute = nil
            pendingTravelMode = travel
            // App in front: open KakaoMap with the route right away – no question first
            if UIApplication.shared.applicationState == .active {
                return await open(destination, travel: travel)
        }
        // iPhone locked or app in the background: iOS does not let the app open KakaoMap – a card waits instead
            confirmation = ActionConfirmation(
                kind: .navigate,
                title: korean ? "“\(destination)”까지 \(travel.koreanName) 길 안내를 시작할까요?" : "Start route to “\(destination)” (\(travel.rawValue))?",
                options: [.init(label: korean ? "카카오맵으로 길 안내" : "Start route", value: destination)])
            openCardWhenUnlocked(korean ? "\(destination)까지 길 안내" : "Route to \(destination)")
            return ActionResult(ok: true, message: Self.waits("The \(travel.rawValue) route to \(destination)"),
                                 shown: Self.waitsShown(destination))
        case .reminder:
            guard let text = action.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
                return ActionResult(ok: false, message: "What should I remind you of?")
            }
            return await addReminder(title: text, date: action.date, time: action.time)
        case .save_photo:
            return await savePhoto()
        case .location:
            return await locate(label: action.label)
        case .youtube:
            if action.playlist != nil || (action.text ?? "").isEmpty && (action.destination ?? "").isEmpty {
                return await playPlaylist(named: action.playlist, shuffle: action.shuffle ?? false)
            }
            return await openYouTube(query: action.text, link: action.destination)
        }
    }

    // MARK: YouTube (official app – playback, Premium and background audio stay with YouTube)

    private static let youTubeHosts: Set<String> = ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be"]

    /// Opens a video link or the search results in the YouTube app (Safari if the app is missing).
    /// Only YouTube's own addresses are accepted – nothing else is ever opened from here.
    private func openYouTube(query: String?, link: String?) async -> ActionResult {
        guard UIApplication.shared.applicationState == .active else {
            openWhenUnlocked(korean ? "유튜브 열기" : "Open YouTube") { [weak self] in await self?.openYouTube(query: query, link: link) }
            return ActionResult(ok: true, message: Self.youTubeWaits)
        }
        var target: URL?
        if let link, let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
           url.scheme == "https", let host = url.host?.lowercased(), Self.youTubeHosts.contains(host) {
            target = url
        } else if let query = query?.trimmingCharacters(in: .whitespacesAndNewlines), !query.isEmpty {
            var comps = URLComponents(string: "https://www.youtube.com/results")
            comps?.queryItems = [URLQueryItem(name: "search_query", value: query)]
            target = comps?.url
        }
        guard let target else { return ActionResult(ok: false, message: "What should I look for on YouTube?") }
        // Universal link: opens the YouTube app when it is installed
        let inApp = await open(target, .video, options: [.universalLinksOnly: true])
        if !inApp {
            guard await open(target, .video) else {
                return ActionResult(ok: false, message: "YouTube could not be opened")
            }
        }
        let what = query.flatMap { $0.isEmpty ? nil : "“\($0)”" } ?? "the video"
        return ActionResult(ok: true, message: "YouTube opened with \(what)\(inApp ? "" : " (in Safari – the YouTube app is not installed)"). The sound plays through the glasses; tapping the video starts it.")
    }

    /// Starts one of the user's registered playlists in the YouTube app: from the first video, or from a random one.
    /// Without a name (or with an unknown one) it answers with the registered names, so Claude can ask which.
    private func playPlaylist(named name: String?, shuffle: Bool) async -> ActionResult {
        let playlists = YouTubePlaylists.shared
        guard !playlists.items.isEmpty else {
            return ActionResult(ok: false, message: "No YouTube playlist is registered yet. The user adds them once under 설정 → 이름과 다른 앱 → 유튜브 재생목록 (name + share link); after that they start by voice.",
                                shown: tr("No YouTube playlist is registered yet", "등록된 재생목록이 아직 없어요. 설정의 유튜브 재생목록에 한 번 넣어 두면 말로 틀 수 있어요"))
        }
        let known = playlists.names.joined(separator: ", ")
        guard let name = name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return ActionResult(ok: true, message: "Nothing was started. Ask the user which playlist to play. Registered playlists: \(known)")
        }
        guard let item = playlists.match(name) else {
            return ActionResult(ok: false, message: "No registered playlist is called “\(name)”. Ask which one they mean. Registered playlists: \(known)")
        }
        guard UIApplication.shared.applicationState == .active else {
            openWhenUnlocked(korean ? "유튜브 \(item.name) 재생" : "Play \(item.name)") { [weak self] in
                await self?.playPlaylist(named: item.name, shuffle: shuffle)
            }
            return ActionResult(ok: true, message: Self.youTubeWaits,
                                shown: tr("\(item.name) starts once this app is in front again", "아이폰을 열면 \(item.name) 재생목록을 바로 틀게요"))
        }
        let videos = await playlists.videoIds(of: item)
        let start = shuffle ? videos.randomElement() : videos.first
        // Example: https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLrAXtmErZgOeiKm4sgNOknGvNjby9efdf (starts playing)
        // Without a video (private playlist, no network): https://www.youtube.com/playlist?list=PL… (shows the list)
        var target = URLComponents(string: start == nil ? "https://www.youtube.com/playlist" : "https://www.youtube.com/watch")
        target?.queryItems = (start.map { [URLQueryItem(name: "v", value: $0)] } ?? []) + [URLQueryItem(name: "list", value: item.listId)]
        guard let url = target?.url else { return ActionResult(ok: false, message: "YouTube could not be opened") }
        let inApp = await open(url, .video, options: [.universalLinksOnly: true])
        if !inApp {
            guard await open(url, .video) else {
                return ActionResult(ok: false, message: "YouTube could not be opened", shown: tr("YouTube could not be opened", "유튜브를 열지 못했어요"))
            }
        }
        let place = inApp ? "the YouTube app" : "Safari (the YouTube app is not installed)"
        guard start != nil else {
            return ActionResult(ok: true, message: "The playlist “\(item.name)” is open in \(place), but it could not be started from here (the playlist is private or the network did not answer): one tap on the screen starts it. Setting the playlist to 일부 공개 in YouTube lets it start by voice.",
                                shown: tr("Opened \(item.name), one tap starts it", "\(item.name) 재생목록을 열었는데 바로 재생되지는 않았어요. 재생목록을 일부 공개로 바꾸면 말만으로 틀 수 있어요"))
        }
        let how = shuffle ? "from a randomly chosen video (after it the playlist continues in its own order)" : "from its first video"
        return ActionResult(ok: true, message: "The playlist “\(item.name)” is playing in \(place) \(how). The sound comes through the glasses; next/pause work on the glasses.", startedPlayback: true,
                            shown: tr("Playing \(item.name)", "\(item.name) 재생목록을 \(shuffle ? "섞어서 " : "")틀게요"))
    }

    // MARK: Reminders (Reminders app)

    private func addReminder(title: String, date: String?, time: String?) async -> ActionResult {
        let granted = (try? await eventStore.requestFullAccessToReminders()) ?? false
        guard granted else {
            return ActionResult(ok: false, message: "No access to Reminders – allow it in iOS Settings for 민자")
        }
        guard let list = eventStore.defaultCalendarForNewReminders() else {
            return ActionResult(ok: false, message: "No reminders list found")
        }
        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = String(title.prefix(200))
        reminder.calendar = list
        let due = Self.dueDate(date: date, time: time)
        if let due {
            reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            reminder.addAlarm(EKAlarm(absoluteDate: due))
        }
        do {
            try eventStore.save(reminder, commit: true)
        } catch {
            print("[Action] Reminder not saved: \(error.localizedDescription)")
            return ActionResult(ok: false, message: "Reminder could not be saved")
        }
        let when = due.map { " for \(Self.dueFormatter.string(from: $0))" } ?? ""
        return ActionResult(ok: true, message: "Reminder “\(reminder.title ?? title)”\(when) saved")
    }

    /// Due date from “YYYY-MM-DD” and/or “HH:MM” (date only → 9 a.m., time only → next occurrence)
    static func dueDate(date: String?, time: String?) -> Date? {
        let clock = (time ?? "").split(separator: ":").compactMap { Int($0) }
        let hasTime = clock.count == 2 && (0...23).contains(clock[0]) && (0...59).contains(clock[1])
        guard let date, !date.isEmpty else {
            return hasTime ? nextOccurrence(of: time)?.date : nil
        }
        let day = date.split(separator: "-").compactMap { Int($0) }
        guard day.count == 3 else { return nil }
        let components = DateComponents(year: day[0], month: day[1], day: day[2],
                                        hour: hasTime ? clock[0] : 9, minute: hasTime ? clock[1] : 0)
        return Calendar.current.date(from: components)
    }

    private static let dueFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE, MMMM d, HH:mm"
        return f
    }()

    // MARK: Save photo to the photo library

    private func savePhoto() async -> ActionResult {
        guard let data = await latestPhoto?() else {
            return ActionResult(ok: false, message: "No photo available – is the camera ready?")
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return ActionResult(ok: false, message: "No access to Photos – allow it in iOS Settings for 민자")
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return ActionResult(ok: true, message: "Photo saved to the photo library")
        } catch {
            print("[Action] Photo not saved: \(error.localizedDescription)")
            return ActionResult(ok: false, message: "Photo could not be saved")
        }
    }

    // MARK: Location (“Where am I?”, “Remember where I parked”)

    private func locate(label: String?) async -> ActionResult {
        let place: String
        do {
            place = try await locator.currentAddress()
        } catch {
            return ActionResult(ok: false, message: error.localizedDescription)
        }
        guard let label = label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else {
            return ActionResult(ok: true, message: "Current location: \(place)")
        }
        let stamp = Self.stampFormatter.string(from: Date())
        guard memory?.add("\(label): \(place) (\(stamp))") != nil else {
            return ActionResult(ok: true, message: "Location: \(place) – memory is off, not saved")
        }
        return ActionResult(ok: true, message: "Remembered – \(label): \(place)")
    }

    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "M/d, HH:mm"
        return f
    }()

    // MARK: Timers and alarms

    private func schedule(label: String, fireDate: Date, trigger: UNNotificationTrigger, isAlarm: Bool) async -> ActionResult {
        let id = Self.idPrefix + UUID().uuidString
        let timer = RunningTimer(id: id, label: label, fireDate: fireDate, isAlarm: isAlarm)
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        if allowed {
            let content = UNMutableNotificationContent()
            content.title = isAlarm ? "⏰ \(label)" : "⏱ \(label)"
            content.body = isAlarm ? tr("It is \(Self.timeFormatter.string(from: fireDate)).", "지금 \(Self.timeFormatter.string(from: fireDate))이에요.") : tr("The timer has expired.", "타이머가 끝났어요.")
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            do {
                try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            } catch {
                return ActionResult(ok: false, message: "Timer could not be set")
            }
        } else {
            // Without notifications: only while the app is open
            fallbackTasks[id] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(0, fireDate.timeIntervalSinceNow) * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.fire(id: id)
            }
        }
        timers.append(timer)
        timers.sort { $0.fireDate < $1.fireDate }
        let when = isAlarm ? "at \(Self.timeFormatter.string(from: fireDate))" : Self.describe(duration: fireDate.timeIntervalSinceNow)
        let note = allowed ? "" : " (notifications are off – only rings while the app is open)"
        return ActionResult(ok: true, message: "\(isAlarm ? "Alarm" : "Timer") “\(label)” set \(when)\(note)")
    }

    func cancelTimers(matching label: String?) async -> ActionResult {
        let query = label?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        let matching = timers.filter { query.isEmpty || $0.label.lowercased().contains(query) }
        guard !matching.isEmpty else { return ActionResult(ok: false, message: "No matching timer is running") }
        let ids = matching.map(\.id)
        center.removePendingNotificationRequests(withIdentifiers: ids)
        ids.forEach { fallbackTasks.removeValue(forKey: $0)?.cancel() }
        timers.removeAll { ids.contains($0.id) }
        return ActionResult(ok: true, message: "\(matching.count) timer(s)/alarm(s) deleted")
    }

    /// Delete a specific timer (tap on the timer in the app)
    func cancel(_ timer: RunningTimer) {
        center.removePendingNotificationRequests(withIdentifiers: [timer.id])
        fallbackTasks.removeValue(forKey: timer.id)?.cancel()
        timers.removeAll { $0.id == timer.id }
    }

    private func fire(id: String) {
        guard let timer = timers.first(where: { $0.id == id }) else { return }
        timers.removeAll { $0.id == id }
        fallbackTasks.removeValue(forKey: id)
        onTimerFired?(timer)
    }

    /// Remove expired entries (e.g. after the app was in the background)
    func refreshTimers() async {
        guard !DemoMode.isActive else { return }
        let pending = Set(await center.pendingNotificationRequests().map(\.identifier))
        timers.removeAll { !pending.contains($0.id) && fallbackTasks[$0.id] == nil }
    }

    /// Next occurrence of a time “HH:MM” (today or tomorrow)
    static func nextOccurrence(of time: String?) -> (components: DateComponents, date: Date)? {
        let parts = (time ?? "").split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        let components = DateComponents(hour: parts[0], minute: parts[1])
        guard let date = Calendar.current.nextDate(after: Date(), matching: components, matchingPolicy: .nextTime) else { return nil }
        return (components, date)
    }

    static func describe(duration: TimeInterval) -> String {
        let total = Int(duration.rounded())
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        let parts = [
            hours > 0 ? "\(hours) hr" : nil,
            minutes > 0 ? "\(minutes) min" : nil,
            hours == 0 && seconds > 0 ? "\(seconds) sec" : nil,
        ].compactMap { $0 }
        return "for " + (parts.isEmpty ? "0 sec" : parts.joined(separator: " "))
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    // MARK: Call and message

    /// "Call" / "Message" for the Korean confirmation title (the English verb also goes to Claude)
    private static func koreanVerb(_ verb: String) -> String { verb == "Call" ? "전화" : "문자 전송" }

    private func prepareContactAction(_ action: PhoneAction, kind: ActionConfirmation.Kind, verb: String) async -> ActionResult {
        if let number = action.number, !number.isEmpty {
            confirmation = ActionConfirmation(kind: kind, title: tr("\(verb) \(number)?", "\(number)에 \(Self.koreanVerb(verb))할까요?"), options: [.init(label: number, value: number)])
            return ActionResult(ok: true, message: "Confirmation shown on the iPhone: \(verb) the given number")
        }
        guard let name = action.contact, !name.isEmpty else { return ActionResult(ok: false, message: "Contact missing") }

        let granted = (try? await contactStore.requestAccess(for: .contacts)) ?? false
        guard granted else {
            return ActionResult(ok: false, message: "No access to Contacts – allow it in iOS Settings for 민자")
        }
        let options = await Self.findNumbers(for: name, in: contactStore)
        guard !options.isEmpty else { return ActionResult(ok: false, message: "No contact “\(name)” with a phone number found") }

        confirmation = ActionConfirmation(kind: kind, title: tr("\(verb) \(name)?", "\(name)에게 \(Self.koreanVerb(verb))할까요?"), options: options)
        // Only names and number type go to Claude – no phone numbers
        let summary = options.count == 1 ? options[0].label : "\(options.count) numbers to choose from"
        return ActionResult(ok: true, message: "Confirmation shown on the iPhone: \(verb) \(summary)")
    }

    /// Contact search off the main thread (CNContactStore blocks)
    private static func findNumbers(for name: String, in store: CNContactStore) async -> [ActionConfirmation.Option] {
        await Task.detached(priority: .userInitiated) {
            let keys: [CNKeyDescriptor] = [
                CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
                CNContactNicknameKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
            ]
            let contacts = (try? store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: name), keysToFetch: keys)) ?? []
            return contacts.prefix(5).flatMap { contact -> [ActionConfirmation.Option] in
                let display = CNContactFormatter.string(from: contact, style: .fullName) ?? contact.nickname
                return contact.phoneNumbers.prefix(4).map { labeled in
                    let kind = labeled.label.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? tr("Phone", "전화")
                    return ActionConfirmation.Option(label: "\(display) (\(kind))", value: labeled.value.stringValue)
                }
            }
        }.value
    }

    // MARK: Confirming

    func confirm(_ option: ActionConfirmation.Option) {
        guard let pending = confirmation else { return }
        confirmation = nil
        waiting = nil
        AppNotices.clearWaiting()
        switch pending.kind {
        case .call:
            let digits = option.value.filter { $0.isNumber || $0 == "+" }
            if let url = URL(string: "tel://\(digits)") { UIApplication.shared.open(url) }
        case .message(let text):
            if MFMessageComposeViewController.canSendText() {
                messageDraft = MessageDraft(recipient: option.value, text: text)
            } else if let url = URL(string: "sms:\(option.value.filter { $0.isNumber || $0 == "+" })") {
                UIApplication.shared.open(url)
            }
        case .navigate:
            Task { onOpenedLater?(await openRoute(chosen: option)) }
        }
    }

    private func openRoute(chosen option: ActionConfirmation.Option) async -> ActionResult {
        guard let route = pendingRoute else { return await open(option.value, travel: pendingTravelMode) }
        pendingRoute = nil
        return await open(route.target, travel: route.travel, navi: route.navi)
    }

    // MARK: Route (KakaoMap – car navigation, walking and public transport; Apple Maps as a fallback)

    enum TravelMode: String {
        case car, walk, transit

        /// Value of KakaoMap's `by` parameter
        var kakao: String {
            switch self {
            case .car: return "CAR"
            case .walk: return "FOOT"
            case .transit: return "PUBLICTRANSIT"
            }
        }

        /// Apple Maps `dirflg`
        var apple: String {
            switch self {
            case .car: return "d"
            case .walk: return "w"
            case .transit: return "r"
            }
        }

        var koreanName: String {
            switch self {
            case .car: return "자동차"
            case .walk: return "도보"
            case .transit: return "대중교통"
            }
        }
    }

    /// Fixed texts on the iPhone in Korean instead of English
    var korean = false
    private var pendingTravelMode: TravelMode = .car
    /// Search area for destinations: South Korea
    static let koreaRegion = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 36.3, longitude: 127.8),
                                                        span: MKCoordinateSpan(latitudeDelta: 7, longitudeDelta: 6))

    enum RouteOutcome {
        /// KakaoNavi guides to the place
        case navi
        /// KakaoMap shows the route to the place
        case route
        /// KakaoMap shows search results – the user picks the place
        case search
        /// KakaoMap's web page (the app did not take the link)
        case web
        case failed
    }

    private func open(_ destination: String, travel: TravelMode) async -> ActionResult {
        switch await openRoute(to: destination, travel: travel) {
            case .route:
                return ActionResult(ok: true, message: "KakaoMap is now open with the \(travel.rawValue) route to \(destination). Say so briefly; guidance starts with one tap on 안내시작 in KakaoMap.",
                             shown: tr("KakaoMap: route to \(destination)", "카카오맵으로 \(destination)까지 길을 열었어요"))
            case .search:
                return ActionResult(ok: true, message: "KakaoMap is now open with the search results for \(destination) – the exact place could not be determined safely. Tell the user to pick the right place there and tap 길찾기.",
                             shown: tr("KakaoMap: search for \(destination)", "카카오맵에서 \(destination) 검색 결과를 열었어요"))
            case .web:
                return ActionResult(ok: true, message: "The KakaoMap app did not open, so the KakaoMap web page with the search for \(destination) was opened instead. Tell the user to tap 앱에서 열기 there.",
                             shown: tr("KakaoMap web page: \(destination)", "카카오맵 웹 페이지에서 \(destination) 검색 결과를 열었어요"))
            case .navi, .failed:
                return ActionResult(ok: false, message: "KakaoMap could not be opened. Tell the user to check that the KakaoMap app is installed; no other map app was opened.",
                             shown: tr("KakaoMap could not be opened", "카카오맵을 열지 못했어요"))
            }
    }

    /// Always KakaoMap, never another map app: the route when the place is certain, KakaoMap's own search
    /// otherwise (a wrong destination is worse than one more tap), its web page as the last resort.
    @discardableResult
    private func openRoute(to destination: String, travel: TravelMode) async -> RouteOutcome {
        // KakaoMap's documented links carry the start (sp) and the search centre (p); without them the app
        // may open with the bare map only. Start = where the iPhone is now.
        let start = await locator.startPoint()
        let from = start.map { "\($0.latitude),\($0.longitude)" }
        if let place = await coordinate(of: destination),
           // Example: kakaomap://route?sp=35.8562,128.4896&ep=37.4979,127.0276&by=FOOT
           let url = URL(string: "kakaomap://route?\(from.map { "sp=\($0)&" } ?? "")ep=\(place.latitude),\(place.longitude)&by=\(travel.kakao)"),
           await open(url, .route) {
            return .route
        }
        var search = URLComponents(string: "kakaomap://search")
        // Example: kakaomap://search?q=한국댓와일러&p=35.8562,128.4896
        // Without a position the search looks around home or work
        let centre = from ?? places?.fallbackCentre.map { "\($0.latitude),\($0.longitude)" }
        search?.queryItems = [URLQueryItem(name: "q", value: destination)] + (centre.map { [URLQueryItem(name: "p", value: $0)] } ?? [])
        if let url = search?.url, await open(url, .route) { return .search }

        var web = URLComponents(string: "https://map.kakao.com/")
        web?.queryItems = [URLQueryItem(name: "q", value: destination)]
        if let url = web?.url, await open(url, .route) { return .web }
        return .failed
    }

    // MARK: Route to the place of a calendar entry (KakaoNavi when the key is set, KakaoMap otherwise)

    private struct RouteTarget {
        /// Spoken and shown
        let name: String
        /// Words for KakaoMap's search when the exact position is not known
        let search: String
        let address: String?
        let coordinate: CLLocationCoordinate2D?
    }

    /// Every car route goes to KakaoNavi once the user's key is entered, because KakaoMap wants a tap on 안내시작.
    /// KakaoMap stays for walking, public transport, without the key, and when the user names it.
    private func wantsNavi(_ navigator: String?, _ travel: TravelMode) -> Bool {
        travel == .car && CalendarPlanner.opensNavi(named: navigator, key: kakaoKey)
    }

    private var pendingRoute: (target: RouteTarget, travel: TravelMode, navi: Bool)?

    private func navigateToEvent(ref: String, travel: TravelMode, navigator: String?) async -> ActionResult {
        guard let event = calendar.destination(ref: ref) else {
            return ActionResult(ok: false, message: "That calendar entry is not known any more. Read the calendar again and use the new ref.")
        }
        let place: CalendarPlanner.Place?
        var fromField = true
        switch event.goal {
        case .place(let found, let source):
            place = found
            fromField = source == .location
        case .several(let addresses):
            return ActionResult(ok: false, message: "The entry “\(event.title)” names several addresses: \(addresses.joined(separator: " / ")). Ask which one, then navigate with destination = exactly that address.")
        case .online, .none:
            guard event.coordinate != nil else {
                return ActionResult(ok: false, message: "The entry “\(event.title)” has no address, neither as its place nor in title or notes\(event.location.isEmpty ? "" : " (place: “\(event.location)”)"). If the title clearly names a place, ask whether to go there; otherwise ask where to go.")
            }
            place = nil
        }
        let name = place?.name ?? place?.address ?? event.title
        let target = RouteTarget(name: name, search: place?.address ?? place?.name ?? event.title, address: place?.address,
                                 // The position belongs to the place field, not to an address from title or notes
                                 coordinate: fromField ? event.coordinate : nil)
        return await navigate(to: target, travel: travel, navi: wantsNavi(navigator, travel))
    }

    /// "집으로 안내해 줘", "회사로 가자"
    private func navigate(toRegistered kind: PlacePlanner.Kind, travel: TravelMode, navigator: String?) async -> ActionResult {
        guard let place = places?.places[kind] else {
            return ActionResult(ok: false, message: "No \(kind.rawValue) address is saved. Ask for the address and offer to save it with home_work.")
        }
        // Never to the middle of a district: without the exact position KakaoMap searches for the address
        let position = place.exact ? CLLocationCoordinate2D(latitude: place.point.latitude, longitude: place.point.longitude) : nil
        let target = RouteTarget(name: kind.title, search: Self.searchable(place.address), address: place.address, coordinate: position)
        return await navigate(to: target, travel: travel, navi: wantsNavi(navigator, travel))
    }

    /// A place the user told the Claude app
    private func navigateToSaved(ref: String, travel: TravelMode, navigator: String?) async -> ActionResult {
        guard let place = inbox.place(ref: ref) else {
            return ActionResult(ok: false, message: "That saved place is not known any more. Call claude_inbox again and use the new ref.")
        }
        let target = RouteTarget(name: place.name, search: Self.searchable(place.address), address: place.address, coordinate: nil)
        return await navigate(to: target, travel: travel, navi: wantsNavi(navigator, travel))
    }

    /// A shop or restaurant the `nearby` tool found
    private func navigateToHit(ref: String, travel: TravelMode, navigator: String?) async -> ActionResult {
        guard let hit = places?.destination(ref: ref) else {
            return ActionResult(ok: false, message: "That search hit is not known any more. Search again with nearby and use the new ref.")
        }
        let target = RouteTarget(name: hit.name, search: hit.name, address: hit.address, coordinate: hit.coordinate)
        return await navigate(to: target, travel: travel, navi: wantsNavi(navigator, travel))
    }

    private func navigate(to target: RouteTarget, travel: TravelMode, navi: Bool) async -> ActionResult {
        guard UIApplication.shared.applicationState == .active else {
            let useNavi = navi && CalendarPlanner.isKakaoKey(kakaoKey)
            pendingRoute = (target, travel, navi)
            confirmation = ActionConfirmation(
                kind: .navigate,
                title: korean ? "“\(target.name)”까지 \(travel.koreanName) 길 안내를 시작할까요?" : "Start route to “\(target.name)” (\(travel.rawValue))?",
                options: [.init(label: korean ? (useNavi ? "카카오내비로 길 안내" : "카카오맵으로 길 안내") : "Start route", value: target.search)])
            openCardWhenUnlocked(korean ? "\(target.name)까지 길 안내" : "Route to \(target.name)")
            return ActionResult(ok: true, message: Self.waits("The route to \(target.name)"),
                                 shown: Self.waitsShown(target.name))
        }
        return await open(target, travel: travel, navi: navi)
    }

    private func open(_ target: RouteTarget, travel: TravelMode, navi: Bool) async -> ActionResult {
        let result = await openRoute(to: target, travel: travel, navi: navi)
        let why = result.why.map { " KakaoNavi was not used: \($0)." } ?? ""
        switch result.outcome {
        case .navi:
            return ActionResult(ok: true, message: "KakaoNavi is now open with the route to \(target.name). Say so in one short sentence; the app steps back afterwards.", startedPlayback: true,
                                shown: tr("KakaoNavi: route to \(target.name)", "카카오내비로 \(target.name)까지 안내해요"))
        case .route:
            return ActionResult(ok: true, message: "KakaoMap is now open with the \(travel.rawValue) route to \(target.name).\(why) Say so briefly; guidance starts with one tap on 안내시작.",
                                 shown: tr("KakaoMap: route to \(target.name)", "카카오맵으로 \(target.name)까지 길을 열었어요"))
        case .search:
            return ActionResult(ok: true, message: "KakaoMap is now open with the search results for \(target.search) – the exact position could not be determined safely.\(why) Tell the user to pick the right place there and tap 길찾기.",
                                 shown: tr("KakaoMap: search for \(target.search)", "카카오맵에서 \(target.search) 검색 결과를 열었어요"))
        case .web:
            return ActionResult(ok: true, message: "The KakaoMap app did not open, so its web page with the search for \(target.search) was opened.\(why) Tell the user to tap 앱에서 열기 there.",
                                 shown: tr("KakaoMap web page: \(target.search)", "카카오맵 웹 페이지에서 \(target.search) 검색 결과를 열었어요"))
        case .failed:
            return ActionResult(ok: false, message: "Neither KakaoNavi nor KakaoMap could be opened.\(why) Tell the user to check that one of them is installed.",
                                 shown: tr("Neither KakaoNavi nor KakaoMap could be opened", "카카오내비와 카카오맵을 모두 열지 못했어요"))
        }
    }

    /// - Returns: what opened, and why it was not KakaoNavi although it was wanted
    private func openRoute(to target: RouteTarget, travel: TravelMode, navi: Bool) async -> (outcome: RouteOutcome, why: String?) {
        var position = target.coordinate
        if position == nil, let address = target.address { position = await geocode(CalendarPlanner.address(in: address) ?? address) }
        if position == nil { position = await coordinate(of: target.search) }
        var why: String?
        if navi {
            if !CalendarPlanner.isKakaoKey(kakaoKey) {
                why = "no Kakao app key is entered under 설정 → 고급 설정 → 카카오 키와 그 밖의 키"
            } else if let position {
                if let url = naviURL(name: target.name, to: position), await open(url, .route) { return (.navi, nil) }
                why = "the KakaoNavi app did not open (is it installed?)"
            } else {
                why = "it needs the exact position of the place, which was not found"
            }
        }
        if let position {
            let start = await locator.startPoint()
            // Example: kakaomap://route?sp=35.8562,128.4896&ep=37.4979,127.0276&by=CAR
            let from = start.map { "sp=\($0.latitude),\($0.longitude)&" } ?? ""
            if let url = URL(string: "kakaomap://route?\(from)ep=\(position.latitude),\(position.longitude)&by=\(travel.kakao)"),
               await open(url, .route) { return (.route, why) }
        }
        return (await openRoute(to: target.search, travel: travel), why)
    }

    /// Built by Kakao's own SDK; the key is set right before, because the SDK stops the app without one
    private func naviURL(name: String, to position: CLLocationCoordinate2D) -> URL? {
        KakaoSDK.initSDK(appKey: kakaoKey)
        let destination = NaviLocation(name: name, x: String(position.longitude), y: String(position.latitude))
        return NaviApi.shared.navigateUrl(destination: destination, option: NaviOption(coordType: .WGS84))
    }

    /// KakaoMap finds nothing for "… 15길 26, 101동 1203호"
    private static func searchable(_ address: String) -> String { CalendarPlanner.address(in: address) ?? address }

    /// Position of a street address; nil when only the town was recognized (that would lead to its centre)
    private func geocode(_ address: String) async -> CLLocationCoordinate2D? {
        guard let mark = try? await CLGeocoder().geocodeAddressString(address, in: nil, preferredLocale: Locale(identifier: "ko_KR")).first,
              mark.thoroughfare != nil || mark.subThoroughfare != nil || mark.postalCode != nil else { return nil }
        // The same street name exists in many towns: a hit in another one than the one named is none
        let found = PlacePlanner.area(found: [mark.administrativeArea, mark.subAdministrativeArea, mark.locality, mark.subLocality], address: "")
        guard PlacePlanner.agrees(address: address, area: found) else { return nil }
        return mark.location?.coordinate
    }

    /// Coordinates only when the place is certain: a street address (exact), or a search hit whose name
    /// matches what was asked for. Anything else goes to KakaoMap's own search, which knows Korean businesses better.
    private func coordinate(of destination: String) async -> CLLocationCoordinate2D? {
        if Self.looksLikeAddress(destination), let position = await geocode(destination) { return position }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = destination
        request.region = Self.koreaRegion
        let response = try? await MKLocalSearch(request: request).start()
        guard let item = response?.mapItems.first, let name = item.name, Self.samePlace(name, destination) else { return nil }
        return item.placemark.coordinate
    }

    /// "성서서로 15길 26", "달서구 월암동 123-4" – not "투다리 2호점"
    static func looksLikeAddress(_ text: String) -> Bool { CalendarPlanner.address(in: text) != nil }

    static func samePlace(_ found: String, _ asked: String) -> Bool { PlacePlanner.samePlace(found, asked) }

    func dismissConfirmation() {
        pendingRoute = nil
        confirmation = nil
        waiting = nil
        AppNotices.clearWaiting()
    }

    /// For demo mode only (screenshots)
    func showDemo(_ confirmation: ActionConfirmation) {
        self.confirmation = confirmation
    }
}

// MARK: - Notifications in the foreground

extension PhoneActionHandler: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let id = notification.request.identifier
        Task { @MainActor in self.fire(id: id) }
        completionHandler([.banner, .sound])
    }
}

// MARK: - Message sheet

/// System sheet for sending an SMS/iMessage – the user taps “Send” themselves.
struct MessageComposeView: UIViewControllerRepresentable {
    let draft: MessageDraft
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let controller = MFMessageComposeViewController()
        controller.recipients = [draft.recipient]
        controller.body = draft.text
        controller.messageComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            onFinish()
        }
    }
}

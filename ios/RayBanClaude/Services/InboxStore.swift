import EventKit
import Foundation
import UIKit

/// Reads what the Claude app saved in the iPhone's Reminders (`InboxPlanner`). Nothing is copied: a reminder that is
/// deleted there is forgotten here. The only thing this app writes is its own empty list.
@MainActor
final class InboxStore: ObservableObject {
    @Published private(set) var items: [InboxPlanner.Item] = []
    @Published private(set) var isAllowed = false
    /// The app's own list is not there and could not be created
    @Published private(set) var listMissing = false

    var places: [InboxPlanner.Place] { InboxPlanner.places(in: items) }

    private let store = EKEventStore()
    private var observer: NSObjectProtocol?
    /// What Claude was shown last: "s2" stays the same place even when a new one arrives meanwhile
    private var listed: [InboxPlanner.Place] = []
    private var reading: Task<Void, Never>?
    private var readAgain = false
    /// A question must not hang on Reminders
    private static let settleTries = 50
    private static let settleStep: UInt64 = 20_000_000

    init() {
        isAllowed = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    // MARK: Access

    /// Asks once while the app is on the screen; afterwards everything works by voice
    func prepare() async {
        if EKEventStore.authorizationStatus(for: .reminder) == .notDetermined {
            guard UIApplication.shared.applicationState != .background else { return }
            let granted = (try? await store.requestFullAccessToReminders()) ?? false
            // A store created before the permission still shows nothing
            if granted { store.reset() }
        }
        isAllowed = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        guard isAllowed else { return }
        createListIfMissing()
        refresh()
    }

    /// The Claude app cannot create a list, so this app does
    private func createListIfMissing() {
        guard ownLists.isEmpty else {
            listMissing = false
            return
        }
        let standard = store.defaultCalendarForNewReminders()?.source
        let others = store.sources.filter { $0.sourceType == .local || $0.sourceType == .calDAV }
        for source in ([standard].compactMap { $0 } + others) {
            let list = EKCalendar(for: .reminder, eventStore: store)
            list.title = InboxPlanner.listTitle
            list.source = source
            do {
                try store.saveCalendar(list, commit: true)
                listMissing = false
                return
            } catch {
                // Some accounts allow no new lists: the next one is tried
                print("[Inbox] List not created: \(error.localizedDescription)")
            }
        }
        listMissing = true
    }

    private var ownLists: [EKCalendar] {
        store.calendars(for: .reminder).filter { InboxPlanner.compact($0.title) == InboxPlanner.compact(InboxPlanner.listTitle) }
    }

    // MARK: Reading

    func refresh() {
        // Changed while it is being read: read once more, or the newest entry would be missing until the next change
        guard reading == nil else { readAgain = true; return }
        reading = Task { [weak self] in
            repeat {
                self?.readAgain = false
                await self?.read()
            } while self?.readAgain == true
            self?.reading = nil
        }
    }

    /// The newest state, but at most a second – then the last one known counts
    func settle() async {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            isAllowed = false
            items = []
            return
        }
        refresh()
        var tries = 0
        while reading != nil, tries < Self.settleTries {
            try? await Task.sleep(nanoseconds: Self.settleStep)
            tries += 1
        }
    }

    private func read() async {
        isAllowed = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
        guard isAllowed else { return }
        let own = Set(ownLists.map(\.calendarIdentifier))
        if !own.isEmpty { listMissing = false }
        let found: [InboxPlanner.Item]? = await withCheckedContinuation { done in
            store.fetchReminders(matching: store.predicateForReminders(in: nil)) { reminders in
                done.resume(returning: reminders?.map { Self.item($0, own: own) })
            }
        }
        // nil = could not be read just now (e.g. locked): what is known stays
        if let found { items = found }
    }

    private nonisolated static func item(_ reminder: EKReminder, own: Set<String>) -> InboxPlanner.Item {
        let due = reminder.dueDateComponents
        return InboxPlanner.Item(id: reminder.calendarItemIdentifier, title: reminder.title ?? "", notes: reminder.notes, location: reminder.location,
                                 created: reminder.creationDate ?? .distantPast, due: due.flatMap { Calendar.current.date(from: $0) },
                                 dueHasTime: due?.hour != nil, done: reminder.isCompleted,
                                 ownList: reminder.calendar.map { own.contains($0.calendarIdentifier) } ?? false)
    }

    // MARK: For Claude

    func listing() -> String {
        guard isAllowed else {
            return "No access to Reminders, so nothing from the Claude app can be read. Tell the user to allow it once: 설정 → 개인정보 보호 및 보안 → 미리 알림 → 민자."
        }
        listed = places
        return InboxPlanner.listing(items, places: listed)
    }

    /// "s2" from the last listing, or the id of a place
    func place(ref: String) -> InboxPlanner.Place? {
        let ref = ref.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        if ref.hasPrefix("s"), let number = Int(ref.dropFirst()), listed.indices.contains(number - 1) { return listed[number - 1] }
        return places.first { $0.id == ref }
    }
}

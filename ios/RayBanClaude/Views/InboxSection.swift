import SwiftUI

/// Settings: what the Claude app saved for this app, and how to say it
struct InboxSection: View {
    @ObservedObject var inbox: InboxStore

    var body: some View {
        Section {
            if !inbox.isAllowed {
                Button { Task { await allow() } } label: {
                    Label(tr("Allow Reminders", "미리 알림 허용하기"), systemImage: "checklist")
                }
            } else if inbox.places.isEmpty {
                Label(tr("No saved addresses yet", "저장된 주소가 아직 없어요"), systemImage: "tray")
            } else {
                ForEach(inbox.places, id: \.id) { place in
                    VStack(alignment: .leading) {
                        Text(place.name)
                        if place.name != place.address { Text(place.address).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            if inbox.isAllowed, inbox.listMissing {
                Label(tr("Create a list called “\(InboxPlanner.listTitle)” in Reminders once", "미리 알림 앱에 “\(InboxPlanner.listTitle)” 목록을 한 번 만들어 주세요"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Color.hudWarn)
            }
        } header: {
            HUDLabel(tr("Saved through Claude", "클로드에서 저장한 주소"))
        } footer: {
            FoldedNote(tr("Tell the Claude app “save this address to the reminders list \(InboxPlanner.listTitle)”, then say here “take me to …”. Delete the reminder and it is forgotten.",
                    "클로드에게 “○○ 주소를 미리 알림 \(InboxPlanner.listTitle) 목록에 저장해 줘”라고 말하면, 여기서 “○○로 안내해 줘”로 길 안내가 열려요. 미리 알림에서 지우면 이 앱도 잊어요."))
        }
    }

    /// iOS asks only once; after a no it is changed in the iPhone's settings
    private func allow() async {
        await inbox.prepare()
        if !inbox.isAllowed, let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
    }
}

import QuickLook
import SwiftUI

/// What the reading aide has kept: listen again, read the notes, share or delete them, and the way to Google Drive
struct ReadingRecordsView: View {
    /// A book may be being read: it waits while a record is played, and goes on afterwards
    let viewModel: SessionViewModel
    @StateObject private var player = RecordPlayer()
    @ObservedObject private var drive = GoogleDriveStore.shared
    @State private var readings: [Reading] = []
    @State private var shown: URL?
    /// The reading that is being explained anew, and what came of it
    @State private var renewing: URL?
    @State private var renewed: (folder: URL, line: String)?
    @State private var clientID = KeychainStore.get(.driveClientID)

    private struct Reading: Identifiable {
        let folder: URL
        let files: [URL]
        var id: URL { folder }
    }

    var body: some View {
        List {
            if readings.isEmpty { Text(tr("Nothing kept yet.", "아직 저장된 기록이 없어요.")) }
            ForEach(readings) { reading in
                Section(reading.folder.lastPathComponent) {
                    ForEach(reading.files.filter { $0.pathExtension == "m4a" }, id: \.self) { file in
                        RecordRow(file: file, title: Self.title(file, in: reading.folder), player: player)
                    }
                    ForEach(reading.files.filter { $0.pathExtension != "m4a" }, id: \.self) { file in
                        HStack {
                            Button { shown = file } label: {
                                Label(Self.title(file, in: reading.folder), systemImage: Self.icon(file))
                            }
                            Spacer()
                            ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.labelStyle(.iconOnly)
                        }
                        .buttonStyle(.pressTinted)
                    }
                    // While it is being read the page itself is explained anew ("설명 시작")
                    if reading.files.contains(where: { ReadingRecord.isSource($0.lastPathComponent) }), ReadingArchive.shared.book?.name != reading.folder.lastPathComponent {
                        Button(renewing == reading.folder ? tr("Explaining…", "설명을 만들고 있어요…") : tr("Explain anew with the settings of now", "지금 설정으로 설명 새로 만들기")) {
                            renewing = reading.folder
                            Task {
                                renewed = (reading.folder, await viewModel.explainRecord(in: reading.folder))
                                renewing = nil
                                load()
                            }
                        }
                        .disabled(renewing != nil)
                    }
                    if let renewed, renewed.folder == reading.folder { Text(renewed.line).font(.footnote) }
                    // The one that is being read still grows: without its folder the rest of the page would be lost
                    if ReadingArchive.shared.book?.name != reading.folder.lastPathComponent {
                        Button(tr("Delete from the iPhone", "아이폰에서 지우기"), role: .destructive) { delete(reading) }.font(.footnote)
                            .disabled(renewing == reading.folder) // its new explanations are being written
                    }
                }
            }
            Section {
                if drive.isSignedIn {
                    Button(tr("Send now", "지금 올리기")) { Task { await drive.sync() } }.disabled(drive.isBusy)
                    Button(tr("Disconnect", "연결 끊기"), role: .destructive) { drive.disconnect() }
                } else {
                    TextField(tr("Google iOS client ID", "구글 iOS 클라이언트 ID"), text: $clientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(tr("Connect Google Drive", "구글 드라이브 연결")) { drive.signIn(clientID: clientID) }
                        .disabled(clientID.isEmpty)
                }
                if let status = drive.status { Text(status).font(.footnote) }
            } header: {
                Text(tr("Google Drive", "구글 드라이브"))
            } footer: {
                Text(tr("Free. Google wants a client ID of your own once; then you sign in once. The app sees only the files it has made itself, in the folder “민자 독서 기록”. Without it the records stay on the iPhone: Files, On My iPhone, this app.",
                        "무료예요. 구글에서 내 클라이언트 ID를 한 번 만들고, 로그인도 한 번만 하면 돼요. 이 앱은 스스로 만든 파일만 볼 수 있고 ‘민자 독서 기록’ 폴더에 저장해요. 연결하지 않아도 기록은 아이폰의 파일 앱, 나의 iPhone, 이 앱 폴더에 있어요."))
            }
        }
        .navigationTitle(tr("Listen again", "다시 듣기"))
        .quickLookPreview($shown)
        .onAppear {
            player.isReading = { [weak viewModel] in viewModel?.reading != nil }
            player.isMeeting = { [weak viewModel] in viewModel?.meeting.isActive == true }
            player.onPlays = { [weak viewModel] in viewModel?.recordPlays($0) }
            load()
        }
        .refreshable { load() }
        .onDisappear { player.stop() }
    }

    private static func icon(_ file: URL) -> String {
        switch file.pathExtension {
        case "jpg", "heic": return "photo"
        default: return "doc.text"
        }
    }

    /// The folder's name stands above already
    private static func title(_ file: URL, in folder: URL) -> String {
        file.deletingPathExtension().lastPathComponent.replacingOccurrences(of: folder.lastPathComponent, with: "").trimmingCharacters(in: .whitespaces)
    }

    private func load() {
        guard let root = ReadingArchive.root else { return }
        func content(_ url: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? [])
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        }
        readings = content(root).reversed().map { Reading(folder: $0, files: content($0)) }
    }

    /// What was sent to Google Drive stays there
    private func delete(_ reading: Reading) {
        if let file = player.file, reading.files.contains(file) { player.stop() }
        try? FileManager.default.removeItem(at: reading.folder)
        load()
    }
}

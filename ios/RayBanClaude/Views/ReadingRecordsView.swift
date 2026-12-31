import QuickLook
import SwiftUI

/// What the reading aide has kept: listen again, read the notes, share or delete them, and the way to Google Drive
struct ReadingRecordsView: View {
    @ObservedObject private var drive = GoogleDriveStore.shared
    @State private var readings: [Reading] = []
    @State private var shown: URL?
    @State private var clientID = KeychainStore.get(.driveClientID)

    private struct Reading: Identifiable {
        let folder: URL
        let files: [URL]
        var id: URL { folder }
    }

    var body: some View {
        List {
            Section {
                if drive.isSignedIn {
                    Button(tr("Send now", "지금 올리기")) { Task { await drive.sync() } }.disabled(drive.isBusy)
                    Button(tr("Disconnect", "연결 끊기"), role: .destructive) { drive.signOut() }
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
            ForEach(readings) { reading in
                Section(reading.folder.lastPathComponent) {
                    ForEach(reading.files, id: \.self) { file in
                        HStack {
                            Button { shown = file } label: {
                                Label(Self.title(file, in: reading.folder), systemImage: file.pathExtension == "m4a" ? "play.circle" : "doc.text")
                            }
                            Spacer()
                            ShareLink(item: file) { Image(systemName: "square.and.arrow.up") }.labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                    }
                    Button(tr("Delete from the iPhone", "아이폰에서 지우기"), role: .destructive) { delete(reading) }.font(.footnote)
                }
            }
            if readings.isEmpty { Text(tr("Nothing kept yet.", "아직 저장된 기록이 없어요.")) }
        }
        .navigationTitle(tr("Records of readings", "독서 기록"))
        .quickLookPreview($shown)
        .onAppear(perform: load)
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
        try? FileManager.default.removeItem(at: reading.folder)
        load()
    }
}

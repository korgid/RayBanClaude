import SwiftUI

/// Register YouTube playlists once (name + share link); afterwards they are started by voice.
struct YouTubePlaylistsView: View {
    @ObservedObject var playlists: YouTubePlaylists

    @State private var name = ""
    @State private var link = ""
    @State private var problem: YouTubePlaylists.Problem?

    var body: some View {
        List {
            Group {
                Section {
                    TextField(tr("Name, e.g. \"Favourite instrumentals\"", "이름 (예: 좋아하는 연주곡)"), text: $name)
                    TextField(tr("Playlist link from YouTube (Share → Copy link)", "유튜브 재생목록 링크 (공유 → 링크 복사)"), text: $link)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button(tr("Add playlist", "재생목록 추가"), action: add)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || link.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let problem {
                        Text(Self.words(problem))
                            .foregroundStyle(Color.hudMuted)
                    }
                } footer: {
                    Text(tr("Say \"play favourite instrumentals\" or \"shuffle favourite instrumentals\"; just \"YouTube\" makes Claude ask which playlist. Set the playlist to Unlisted or Public in YouTube – a Private one can only be opened, not started.", "“좋아하는 연주곡 틀어 줘”, “좋아하는 연주곡 섞어서 틀어 줘”라고 말하세요. “유튜브”라고만 하면 어떤 재생목록인지 물어봐요. 유튜브에서 재생목록 공개 범위를 ‘일부 공개’나 ‘공개’로 두세요. ‘비공개’는 목록 화면까지만 열려요."))
                }

                Section {
                    if playlists.items.isEmpty {
                        Text(tr("No playlist yet.", "아직 등록한 재생목록이 없어요.")).foregroundStyle(Color.hudMuted)
                    }
                    ForEach(playlists.items) { item in
                        LabeledContent(item.name, value: item.listId)
                    }
                    .onDelete { playlists.remove(at: $0) }
                } header: {
                    HUDLabel(tr("My playlists", "내 재생목록"))
                }
            }
            .hudSection()
        }
        .navigationTitle(tr("YouTube playlists", "유튜브 재생목록"))
        .onChange(of: name + link) { _, _ in if !(name + link).isEmpty { problem = nil } }
    }

    private static func words(_ problem: YouTubePlaylists.Problem) -> String {
        switch problem {
        case .name: return tr("The name needs at least one letter, so that you can say it.", "말로 부를 수 있게 이름에 글자를 넣어 주세요.")
        case .full: return tr("\(YouTubePlaylists.maxItems) playlists are saved already. Delete one first.", "재생목록은 \(YouTubePlaylists.maxItems)개까지 저장해요. 쓰지 않는 것을 먼저 지워 주세요.")
        case .link: return tr("This link has no playlist in it. Open the playlist in YouTube and copy its link.", "이 링크에는 재생목록이 없어요. 유튜브에서 재생목록을 열고 그 링크를 복사해 주세요.")
        }
    }

    private func add() {
        problem = playlists.add(name: name, link: link)
        guard problem == nil else { return }
        name = ""
        link = ""
    }
}

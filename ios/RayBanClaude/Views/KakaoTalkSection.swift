import SwiftUI

/// Settings: the one-time Kakao login for messages to the user's own chat, and a test message
struct KakaoTalkSection: View {
    @ObservedObject var sender: KakaoTalkSender
    @State private var result: KakaoTalkSender.Outcome?

    var body: some View {
        Section {
            if sender.isLoggedIn {
                button(tr("Send a test message", "시험 메시지 보내기"), "paperplane") {
                    result = await sender.send(tr("Test from Meta Adventurer Claude", "Meta Adventurer Claude에서 보낸 시험 메시지예요."))
                }
                button(tr("Log out of Kakao", "카카오 로그아웃"), "rectangle.portrait.and.arrow.right") {
                    await sender.logOut()
                    result = nil
                }
            } else {
                button(tr("Log in to Kakao", "카카오 로그인"), "person.crop.circle") { result = await sender.logIn() }
            }
            if let result {
                Label(result.shown, systemImage: result.ok ? "checkmark.circle" : "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(result.ok ? Color.primary : Color.hudWarn)
            }
        } header: {
            HUDLabel(tr("KakaoTalk", "카카오톡"))
        } footer: {
            Text(tr("Log in once, then say “send this to KakaoTalk”. Messages only go to your own chat, and only when you say so. Uses the native app key above. At Kakao Developers, Kakao Login and the consent item 카카오톡 메시지 전송 have to be on.",
                    "한 번 로그인해 두면 “이거 카톡으로 보내 줘”라고 말해서 보내요. 나와의 채팅으로만, 말씀하실 때만 보내요. 위에 넣은 네이티브 앱 키를 함께 써요. 카카오 개발자 사이트에서 카카오 로그인과 동의항목 ‘카카오톡 메시지 전송’을 켜 두어야 해요."))
        }
    }

    private func button(_ title: String, _ symbol: String, _ action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: {
            HStack {
                Label(title, systemImage: symbol)
                if sender.isBusy {
                    Spacer()
                    ProgressView()
                }
            }
        }
        .disabled(sender.isBusy)
    }
}

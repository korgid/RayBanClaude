import Foundation
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKTalk
import KakaoSDKTemplate
import KakaoSDKUser

/// Sends text to the user's own KakaoTalk chat ("나와의 채팅") – to nobody else. Works with the iPhone locked, because no
/// other app is opened. Needs the native app key from Settings and one login with the Kakao account.
///
/// The login runs in the system's own login window, which brings the answer back by itself: the `kakao<key>` address
/// need not be in Info.plist, where the key would be public with this repository. The way through the KakaoTalk app
/// (`loginWithKakaoTalk`) would need it.
@MainActor
final class KakaoTalkSender: ObservableObject {
    struct Outcome {
        let ok: Bool
        /// For Claude
        let message: String
        /// For the screen
        let shown: String
    }

    @Published private(set) var isLoggedIn = false
    @Published private(set) var isBusy = false

    /// Native app key of the user's own Kakao app
    var key = "" {
        didSet { if key != oldValue { refresh() } }
    }

    private static let messageScope = "talk_message"
    /// Kakao wants at least one address in every message and shows its button "자세히 보기" only where an address can be used.
    /// There is nothing to open: the text is complete, and `kakao<key>` cannot be in the public Info.plist. An address
    /// for Android alone meets the rule and leaves no button on the iPhone.
    private static let link = Link(androidExecutionParams: ["from": "message"])
    /// Known to be accepted, but with a button that opens nothing: only when Kakao refuses the one above
    private static let linkWithButton = Link(iosExecutionParams: ["from": "message"])
    private static let sendTimeout: UInt64 = 20
    /// The user types a password meanwhile
    private static let loginTimeout: UInt64 = 300

    private var hasKey: Bool { CalendarPlanner.isKakaoKey(key) }

    /// Kakao's SDK stops the app when it is used without a key
    private func refresh() {
        guard hasKey else {
            isLoggedIn = false
            return
        }
        KakaoSDK.initSDK(appKey: key)
        isLoggedIn = AuthApi.hasToken()
    }

    // MARK: Login (once, on the screen)

    func logIn() async -> Outcome {
        refresh()
        guard hasKey else { return Self.noKey }
        guard !isBusy else { return Self.busy }
        isBusy = true
        defer {
            isBusy = false
            isLoggedIn = AuthApi.hasToken()
        }
        do {
            try await Self.wait(Self.loginTimeout) { done in
                UserApi.shared.loginWithKakaoAccount { _, error in done(error) }
            }
            // The consent for messages is asked for separately when the login did not include it
            if try await !Self.mayMessage() {
                try await Self.wait(Self.loginTimeout) { done in
                    UserApi.shared.loginWithKakaoAccount(scopes: [Self.messageScope]) { _, error in done(error) }
                }
            }
            guard try await Self.mayMessage() else { return Self.noConsent }
            return Outcome(ok: true, message: "Logged in.", shown: tr("Kakao login done", "카카오 로그인을 마쳤어요"))
        } catch {
            return Self.explain(error)
        }
    }

    func logOut() async {
        refresh()
        guard hasKey, !isBusy else { return }
        isBusy = true
        // The SDK forgets the login on this iPhone even when Kakao cannot be reached
        try? await Self.wait(Self.sendTimeout) { done in UserApi.shared.logout { error in done(error) } }
        isBusy = false
        isLoggedIn = AuthApi.hasToken()
    }

    // MARK: Sending

    func send(_ text: String) async -> Outcome {
        refresh()
        guard hasKey else { return Self.noKey }
        guard isLoggedIn else { return Self.noLogin }
        guard let pieces = KakaoTalkPlanner.pieces(of: text) else {
            return Outcome(ok: false, message: "NOT sent: too long for KakaoTalk. Shorten it to at most 800 characters and call kakao_talk again.",
                           shown: tr("Too long for KakaoTalk", "카톡으로 보내기에는 글이 너무 길어요"))
        }
        guard !pieces.isEmpty else {
            return Outcome(ok: false, message: "NOT sent: the text is empty. Ask the user what to send.", shown: tr("Nothing to send", "보낼 내용이 없어요"))
        }
        guard !isBusy else { return Self.busy }
        isBusy = true
        defer {
            isBusy = false
            isLoggedIn = AuthApi.hasToken()
        }
        for (index, piece) in pieces.enumerated() {
            do {
                do {
                    try await Self.deliver(piece, Self.link)
                } catch let error as SdkError {
                    // Refused for its form, so nothing has arrived yet
                    guard case .ApiFailed(let reason, _) = error, reason == .BadParameter else { throw error }
                    try await Self.deliver(piece, Self.linkWithButton)
                }
            } catch {
                let problem = Self.explain(error)
                guard index > 0 else { return problem }
                return Outcome(ok: false, message: "Only \(index) of \(pieces.count) messages arrived. \(problem.message)",
                               shown: tr("Only \(index) of \(pieces.count) messages were sent", "카톡 \(pieces.count)개 중 \(index)개만 보냈어요"))
            }
        }
        return Outcome(ok: true, message: "Sent to the user's own KakaoTalk chat (나와의 채팅)\(pieces.count > 1 ? " as \(pieces.count) messages" : ""). Confirm in one short sentence, without reading the text out.",
                       shown: tr("Sent to your own KakaoTalk chat", "나와의 채팅으로 보냈어요"))
    }

    private static func deliver(_ text: String, _ link: Link) async throws {
        try await wait(sendTimeout) { done in
            TalkApi.shared.sendDefaultMemo(templatable: TextTemplate(text: text, link: link)) { error in done(error) }
        }
    }

    // MARK: Kakao's answers

    private static func mayMessage() async throws -> Bool {
        var agreed = false
        try await wait(sendTimeout) { done in
            UserApi.shared.scopes(scopes: [messageScope]) { info, error in
                agreed = info?.scopes?.contains { $0.id == messageScope && $0.agreed } ?? false
                done(error)
            }
        }
        return agreed
    }

    private struct NoAnswer: Error {}

    /// Kakao's SDK answers through a callback, and in some cases never (a login window that cannot open on a locked
    /// iPhone): then `NoAnswer` after the given seconds
    private static func wait(_ seconds: UInt64, _ start: (@escaping (Error?) -> Void) -> Void) async throws {
        let once = Once()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            once.continuation = continuation
            Task {
                try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                once.finish(NoAnswer())
            }
            start { error in once.finish(error) }
        }
    }

    /// A continuation may be resumed only once, but answer and time limit can both arrive – on different threads
    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        var continuation: CheckedContinuation<Void, Error>?

        func finish(_ error: Error?) {
            lock.lock()
            let waiting = continuation
            continuation = nil
            lock.unlock()
            if let error { waiting?.resume(throwing: error) } else { waiting?.resume() }
        }
    }

    private static var noKey: Outcome {
        Outcome(ok: false, message: "NOT sent: no Kakao app key is entered under 설정 → 고급 설정 → 카카오 키와 그 밖의 키. Say so in one short sentence.",
                shown: tr("The Kakao app key is missing (Settings → Directions)", "카카오 앱 키가 없어요 (설정 → 고급 설정 → 카카오 키와 그 밖의 키)"))
    }

    private static var noLogin: Outcome {
        Outcome(ok: false, message: "NOT sent: the user has to log in to Kakao once under 설정 → 이름과 다른 앱 → 카카오톡. Say so in one short sentence.",
                shown: tr("Please log in to Kakao once (Settings → KakaoTalk)", "카카오 로그인이 필요해요 (설정 → 이름과 다른 앱 → 카카오톡)"))
    }

    private static var noConsent: Outcome {
        Outcome(ok: false, message: "NOT sent: the consent “카카오톡 메시지 전송” is missing. Tell the user to log in again under 설정 → 이름과 다른 앱 → 카카오톡 and to agree to it.",
                shown: tr("The consent for KakaoTalk messages is missing. Check that it is switched on in Kakao Developers (동의항목), then log in again.",
                          "‘카카오톡 메시지 전송’ 동의가 없어요. 카카오 개발자 사이트의 동의항목에서 켠 뒤 다시 로그인해 주세요"))
    }

    private static var busy: Outcome {
        Outcome(ok: false, message: "NOT sent: another message or the login is still running. Tell the user to try again in a moment.",
                shown: tr("KakaoTalk is still busy", "카톡 작업이 아직 끝나지 않았어요"))
    }

    private static func explain(_ error: Error) -> Outcome {
        print("[KakaoTalk] \(error)")
        if error is NoAnswer {
            return Outcome(ok: false, message: "Kakao did not answer in time; it is not certain whether the message arrived. Tell the user to look into 나와의 채팅 before sending it again.",
                           shown: tr("Kakao did not answer in time", "카카오에서 제때 답이 없었어요. 나와의 채팅을 확인해 주세요"))
        }
        guard let error = error as? SdkError else {
            return Outcome(ok: false, message: "NOT sent: no connection to Kakao. Tell the user to check the internet connection.",
                           shown: tr("No connection to Kakao", "카카오에 연결하지 못했어요. 인터넷을 확인해 주세요"))
        }
        if error.isInvalidTokenError() {
            // Expired (60 days without use) or withdrawn: Settings offers the login again
            TokenManager.manager.deleteToken()
            return noLogin
        }
        switch error {
        case .ClientFailed(let reason, _):
            if reason == .Cancelled {
                return Outcome(ok: false, message: "NOT sent: the login was cancelled.", shown: tr("The login was cancelled", "로그인을 취소했어요"))
            }
            if reason == .TokenNotFound { return noLogin }
        case .ApiFailed(let reason, _):
            if reason == .InsufficientScope || reason == .UnsupportedApi { return noConsent }
        case .AuthFailed(let reason, _):
            if reason == .Misconfigured || reason == .InvalidClient || reason == .Unauthorized || reason == .UnauthorizedClient {
                return Outcome(ok: false, message: "NOT sent: Kakao refused the app. The settings at Kakao Developers have to be checked.",
                               shown: tr("Kakao refused the login. Check at Kakao Developers that Kakao Login is on and the bundle ID is right.",
                                         "카카오가 로그인을 거절했어요. 카카오 개발자 사이트에서 카카오 로그인이 켜져 있는지, 번들 ID가 맞는지 확인해 주세요"))
            }
        case .AppsFailed: break
        }
        return Outcome(ok: false, message: "NOT sent: Kakao refused it. Tell the user it was not sent and offer to try again later.",
                       shown: tr("Kakao did not accept it", "카카오가 받아들이지 않았어요. 잠시 뒤 다시 시도해 주세요"))
    }
}

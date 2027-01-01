import AuthenticationServices
import CryptoKit
import UIKit

/// Takes the files of `ReadingArchive` to the user's Google Drive. Free; one sign-in, afterwards by itself. What cannot be sent now
/// (no network) goes with the next page or the next reading.
@MainActor
final class GoogleDriveStore: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleDriveStore()

    @Published private(set) var isSignedIn = !KeychainStore.get(.driveRefreshToken).isEmpty
    @Published private(set) var isBusy = false
    /// For Settings: what went wrong last, or that everything is there
    @Published private(set) var status: String?

    private var token: (value: String, until: Date)?
    private var session: ASWebAuthenticationSession?
    private var again = false
    /// The user pressed "연결 끊기": nothing has gone wrong
    private var leftOnPurpose = false

    private static let sentKey = "RayBanClaudeDriveSent"
    private static let folderKey = "RayBanClaudeDriveFolder"
    private static let accountKey = "RayBanClaudeDriveAccount"
    private static let tokenMargin: TimeInterval = 120
    private static let timeout: TimeInterval = 60

    private enum Failure: Error { case signedOut, http(Int), badAnswer }

    /// Path below 독서 기록 → id in Drive and the size and time that were sent
    private struct Sent: Codable { let id: String; let mark: String }
    private var sent: [String: Sent] {
        get { UserDefaults.standard.data(forKey: Self.sentKey).flatMap { try? JSONDecoder().decode([String: Sent].self, from: $0) } ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.sentKey) }
    }

    // MARK: - Sign in

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow) ?? windows.first ?? ASPresentationAnchor()
    }

    func signIn(clientID pasted: String) {
        guard let clientID = DrivePlanner.clientID(pasted) else {
            status = tr("That is not an iOS client ID.", "iOS 클라이언트 ID 모양이 아니에요. 끝이 .apps.googleusercontent.com인지 확인해 주세요.")
            return
        }
        let verifier = DrivePlanner.webSafe(Self.random(32))
        let state = DrivePlanner.webSafe(Self.random(16))
        let challenge = DrivePlanner.webSafe(Data(SHA256.hash(data: Data(verifier.utf8))))
        guard let url = DrivePlanner.signIn(clientID: clientID, challenge: challenge, state: state) else { return }
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: DrivePlanner.scheme(clientID)) { [weak self] answer, _ in
            Task { @MainActor in
                guard let self else { return }
                self.session = nil
                guard let answer, let code = DrivePlanner.code(in: answer, state: state) else {
                    self.status = tr("The sign-in was not completed.", "로그인이 끝나지 않았어요.")
                    return
                }
                await self.finish(code: code, verifier: verifier, clientID: clientID)
            }
        }
        session.presentationContextProvider = self
        self.session = session
        if !session.start() { status = tr("The sign-in page did not open.", "로그인 화면이 열리지 않았어요.") }
    }

    private static func random(_ count: Int) -> Data { Data((0..<count).map { _ in UInt8.random(in: .min ... .max) }) }

    private func finish(code: String, verifier: String, clientID: String) async {
        do {
            let answer = try await ask([("client_id", clientID), ("code", code), ("code_verifier", verifier),
                                        ("grant_type", "authorization_code"), ("redirect_uri", DrivePlanner.redirect(clientID))])
            guard let refresh = answer["refresh_token"] as? String, keep(answer) else { throw Failure.badAnswer }
            KeychainStore.set(clientID, for: .driveClientID)
            KeychainStore.set(refresh, for: .driveRefreshToken)
            leftOnPurpose = false
            await forgetOtherAccount()
            isSignedIn = true
            status = tr("Signed in. New readings go to Google Drive.", "연결됐어요. 독서 기록이 구글 드라이브에 저장돼요.")
            await sync()
        } catch {
            print("[Drive] Sign-in failed: \(error)")
            status = tr("Google did not accept the sign-in.", "구글이 로그인을 받아 주지 않았어요. 클라이언트 ID를 확인해 주세요.")
        }
    }

    /// Another Google account than before has none of the files, although they were sent once
    private func forgetOtherAccount() async {
        guard let about = try? await get("https://www.googleapis.com/drive/v3/about?fields=user(permissionId)"),
              let account = (about["user"] as? [String: Any])?["permissionId"] as? String else { return }
        let defaults = UserDefaults.standard
        if let before = defaults.string(forKey: Self.accountKey), before != account {
            defaults.removeObject(forKey: Self.sentKey)
            defaults.removeObject(forKey: Self.folderKey)
        }
        defaults.set(account, forKey: Self.accountKey)
    }

    private func get(_ address: String) async throws -> [String: Any] {
        guard let url = URL(string: address) else { throw Failure.badAnswer }
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        return try await send(request)
    }

    func disconnect() {
        leftOnPurpose = true
        signOut()
    }

    private func signOut() {
        KeychainStore.set("", for: .driveRefreshToken)
        token = nil
        isSignedIn = false
        status = nil
    }

    private func ask(_ fields: [(String, String)]) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = DrivePlanner.form(fields)
        return try await send(request)
    }

    @discardableResult
    private func keep(_ answer: [String: Any]) -> Bool {
        guard let value = answer["access_token"] as? String else { return false }
        token = (value, Date().addingTimeInterval((answer["expires_in"] as? Double ?? 0) - Self.tokenMargin))
        return true
    }

    private func accessToken() async throws -> String {
        if let token, token.until > Date() { return token.value }
        let refresh = KeychainStore.get(.driveRefreshToken)
        guard !refresh.isEmpty else { throw Failure.signedOut }
        do {
            let answer = try await ask([("client_id", KeychainStore.get(.driveClientID)), ("grant_type", "refresh_token"), ("refresh_token", refresh)])
            guard keep(answer), let token else { throw Failure.badAnswer }
            return token.value
        } catch Failure.http(let code) where code == 400 || code == 401 { // run out or taken back
            signOut()
            throw Failure.signedOut
        }
    }

    private func send(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw Failure.http(code) }
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    // MARK: - Files

    /// Everything that is new or has changed since it was sent
    func sync() async {
        guard isSignedIn else { return }
        guard !isBusy else { again = true; return }
        isBusy = true
        defer { isBusy = false }
        await leaveTrash()
        repeat {
            again = false
            do {
                var isWhole = true
                for (path, file, mark) in Self.files() where sent[path]?.mark != mark {
                    // One file that Google refuses, or that was just deleted here, must not keep all the others back
                    do { try await upload(file, path: path, mark: mark) } catch let error where !Self.stopsAll(error) {
                        print("[Drive] \(path) left out: \(error)")
                        isWhole = false
                    }
                }
                status = !isWhole ? tr("Some files could not be sent. I try again with the next page.", "몇 개는 구글 드라이브에 올리지 못했어요. 다음에 다시 올릴게요. 기록은 아이폰에 있어요.") : tr("Everything is in Google Drive.", "독서 기록이 모두 구글 드라이브에 있어요.")
            } catch Failure.signedOut {
                status = leftOnPurpose ? nil : tr("Google wants you to sign in again.", "구글 로그인이 끝났어요. 다시 연결해 주세요. 기록은 아이폰에 그대로 있어요.")
                return
            } catch {
                print("[Drive] Upload failed: \(error)")
                status = tr("Could not reach Google Drive. I try again with the next page.", "구글 드라이브에 올리지 못했어요. 다음 쪽을 읽을 때 다시 올릴게요. 기록은 아이폰에 있어요.")
                return
            }
        } while again
    }

    /// Finished files of all readings: a sound that is still growing has no closed file yet and is left out by `ReadingArchive`,
    /// which calls `sync` after closing it
    private static func files() -> [(path: String, file: URL, mark: String)] {
        guard let root = ReadingArchive.root else { return [] }
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        return folders.sorted { $0.path < $1.path }.flatMap { folder -> [(String, URL, String)] in
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)) ?? []
            return files.filter { !ReadingRecord.isPicture($0.lastPathComponent) }.sorted { $0.path < $1.path }.map { file in
                let values = try? file.resourceValues(forKeys: keys)
                return ("\(folder.lastPathComponent)/\(file.lastPathComponent)", file, "\(values?.fileSize ?? 0) \(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)")
            }
        }
    }

    /// No network, signed out, or Google is busy: the next file would fail in the same way
    private static func stopsAll(_ error: Error) -> Bool {
        if error is URLError { return true }
        guard let failure = error as? Failure else { return false }
        switch failure {
        case .signedOut, .badAnswer: return true
        case .http(let code): return code == 401 || code == 429 || code >= 500
        }
    }

    /// The user has put the folder into Drive's trash: what goes in there now would be lost after 30 days, although it says "sent"
    private func leaveTrash() async {
        guard let known = UserDefaults.standard.string(forKey: Self.folderKey),
              let found = try? await get("https://www.googleapis.com/drive/v3/files/\(known)?fields=trashed"), found["trashed"] as? Bool == true else { return }
        UserDefaults.standard.removeObject(forKey: Self.folderKey)
    }

    private func upload(_ file: URL, path: String, mark: String) async throws {
        let content = try Data(contentsOf: file)
        // Changed (the note grows): the same file in Drive. Deleted there by the user: it is made anew
        if let known = sent[path] {
            do {
                try await put(content, name: file.lastPathComponent, id: known.id, parent: nil)
                // In the trash together with the folder
                if let found = try? await get("https://www.googleapis.com/drive/v3/files/\(known.id)?fields=trashed"), found["trashed"] as? Bool == true { throw Failure.http(404) }
                sent[path] = Sent(id: known.id, mark: mark)
                return
            } catch Failure.http(404) {}
        }
        let id: String
        do {
            id = try await put(content, name: file.lastPathComponent, id: nil, parent: try await folder())
        } catch Failure.http(404) { // the folder was deleted
            UserDefaults.standard.removeObject(forKey: Self.folderKey)
            id = try await put(content, name: file.lastPathComponent, id: nil, parent: try await folder())
        }
        sent[path] = Sent(id: id, mark: mark)
    }

    @discardableResult
    private func put(_ content: Data, name: String, id: String?, parent: String?) async throws -> String {
        let boundary = "reading-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/upload/drive/v3/files\(id.map { "/\($0)" } ?? "")?uploadType=multipart&fields=id")!,
                                 timeoutInterval: Self.timeout)
        request.httpMethod = id == nil ? "POST" : "PATCH"
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/related; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = DrivePlanner.upload(name: name, parent: parent, content: content, boundary: boundary)
        guard let made = try await send(request)["id"] as? String else { throw Failure.badAnswer }
        return made
    }

    private func folder() async throws -> String {
        if let known = UserDefaults.standard.string(forKey: Self.folderKey) { return known }
        var request = URLRequest(url: URL(string: "https://www.googleapis.com/drive/v3/files?fields=id")!, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["name": "민자 독서 기록", "mimeType": "application/vnd.google-apps.folder"])
        guard let id = try await send(request)["id"] as? String else { throw Failure.badAnswer }
        UserDefaults.standard.set(id, forKey: Self.folderKey)
        return id
    }
}

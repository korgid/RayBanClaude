import Foundation

// What stays of a reading: the sound of what was read aloud and a note with everything that was explained (user, 2026-12-31).
// Names, texts and requests only, without files or network: checked before every build (ios/Checks/Reading).

/// One round: the pages of one picture
struct ReadingRecordPart: Equatable {
    let time: Date
    var notes: [ReadingNote] = []
    /// Name of its sound file, once there is one
    var sound: String?
    /// Numbers in the book
    var pages: [Int] = []
    /// How much was legible, estimated
    var legibility: String?
}

enum ReadingRecord {
    static let folder = "독서 기록"

    private static func stamp(_ date: Date, _ format: String, in zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    /// One folder for each reading; no colon, Files does not like it
    static func name(startedAt date: Date, in zone: TimeZone = .current) -> String { stamp(date, "yyyy-MM-dd HH.mm.ss", in: zone) }

    static func soundName(_ number: Int, of reading: String, pages: [Int] = []) -> String {
        "\(reading) 소리 \(number < 10 ? "0" : "")\(number)\(pages.isEmpty ? "" : " (\(span(pages)))").m4a"
    }
    /// "160쪽", "160~161쪽"
    static func span(_ pages: [Int]) -> String {
        guard let first = pages.first, let last = pages.last else { return "" }
        return first == last ? "\(first)쪽" : "\(first)~\(last)쪽"
    }
    /// - Parameter picture: the glasses deliver HEIC in full resolution and JPEG out of the stream; under the wrong name nothing opens it
    static func pictureName(_ number: Int, of reading: String, picture: Data = Data()) -> String {
        "\(reading) 사진 \(number < 10 ? "0" : "")\(number).\(picture.dropFirst(4).starts(with: Array("ftyp".utf8)) ? "heic" : "jpg")"
    }
    static func noteName(of reading: String) -> String { "\(reading) 노트.txt" }

    /// Written anew after every round, so that an app that was ended loses nothing
    static func note(startedAt date: Date, levels: [ReadingLevel], parts: [ReadingRecordPart], in zone: TimeZone = .current) -> String {
        let head = "독서 노트\n\(stamp(date, "yyyy-MM-dd HH:mm", in: zone)) 시작, 설명 수준: \(levels.map(\.korean).joined(separator: ", 그다음 "))"
        let body = parts.compactMap { part -> String? in
            guard !part.notes.isEmpty || part.sound != nil else { return nil }
            // The number in the book, never which picture it was (user, 2027-01-01)
            let title = (part.pages.isEmpty ? "" : "[\(span(part.pages))] ") + stamp(part.time, "HH:mm", in: zone) + (part.sound.map { " (\($0))" } ?? "")
                + (part.legibility.map { "\n인식률(추정): \($0)" } ?? "")
            let lines = part.notes.isEmpty ? ["설명한 말이 없어요."] : part.notes.map { "- " + ($0.field.map { "[\($0.korean)] " } ?? "") + $0.kept.replacingOccurrences(of: "\n", with: "\n  ") }
            return ([title] + lines).joined(separator: "\n")
        }
        // To look something up later, by what it was good for
        let all = parts.flatMap(\.notes)
        let fields = ReadingField.allCases.compactMap { field -> String? in
            let terms = all.filter { $0.kind == field.kind }.map(\.term)
            return terms.isEmpty ? nil : "\(field.korean): \(terms.joined(separator: ", "))"
        }
        let learned = fields.isEmpty ? [] : ["분야별로 모아 보기\n" + fields.joined(separator: "\n")]
        return ([head] + body + learned).joined(separator: "\n\n") + "\n"
    }
}

/// Google Drive with the smallest right there is (`drive.file`): the app sees only the files it has made itself. Signed in once with
/// a client of the user's own Google Cloud project, because a client in a public repository would be everybody's.
enum DrivePlanner {
    static let scope = "https://www.googleapis.com/auth/drive.file"
    private static let clientEnd = ".apps.googleusercontent.com"

    /// Pasted with spaces or a line break around it (example: 123456-abc1def.apps.googleusercontent.com, https://regex101.com)
    static func clientID(_ pasted: String) -> String? {
        let id = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        return id.range(of: "^[0-9]+-[a-z0-9]+\\.apps\\.googleusercontent\\.com$", options: .regularExpression) == nil ? nil : id
    }

    /// Google's scheme for iOS clients: the client id the other way round
    static func scheme(_ clientID: String) -> String { "com.googleusercontent.apps." + clientID.dropLast(clientEnd.count) }
    static func redirect(_ clientID: String) -> String { scheme(clientID) + ":/oauth2redirect" }

    static func signIn(clientID: String, challenge: String, state: String) -> URL? {
        var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        parts?.queryItems = [("client_id", clientID), ("redirect_uri", redirect(clientID)), ("response_type", "code"), ("scope", scope),
                             ("code_challenge", challenge), ("code_challenge_method", "S256"), ("state", state)].map { URLQueryItem(name: $0.0, value: $0.1) }
        return parts?.url
    }

    /// nil: refused, or not the answer to this question
    static func code(in answer: URL, state: String) -> String? {
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        return value("state") == state ? value("code").flatMap { $0.isEmpty ? nil : $0 } : nil
    }

    static func form(_ fields: [(String, String)]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(fields.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")" }.joined(separator: "&").utf8)
    }

    /// base64 as it may stand in an address
    static func webSafe(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    static func mimeType(_ name: String) -> String { name.hasSuffix(".m4a") ? "audio/mp4" : name.hasSuffix(".jpg") ? "image/jpeg" : name.hasSuffix(".heic") ? "image/heic" : "text/plain; charset=UTF-8" }

    /// Name and content in one request
    static func upload(name: String, parent: String?, content: Data, boundary: String) -> Data {
        var about: [String: Any] = ["name": name]
        if let parent { about["parents"] = [parent] }
        let json = (try? JSONSerialization.data(withJSONObject: about, options: [.sortedKeys])) ?? Data()
        var body = Data("--\(boundary)\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n".utf8)
        body.append(json)
        body.append(Data("\r\n--\(boundary)\r\nContent-Type: \(mimeType(name))\r\n\r\n".utf8))
        body.append(content)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return body
    }
}

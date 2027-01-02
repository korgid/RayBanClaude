import Foundation

/// Where the thoughts are kept: on this iPhone only
extension ThoughtBook {
    private static var file: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("thoughts.json")
    }
    static var stored: ThoughtBook {
        get { ThoughtBook(thoughts: StoredList.read(Thought.self, at: file)) }
        set { try? JSONEncoder().encode(newValue.thoughts).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
    }
}

import SwiftUI

/// The Claude app's icon, fetched from the App Store and kept on this iPhone. Without it the word "클로드" is shown.
@MainActor
final class ClaudeAppIcon: ObservableObject {
    static let shared = ClaudeAppIcon()

    @Published private(set) var image: UIImage?

    private static let timeout: TimeInterval = 15
    private var isLoading = false

    private static let file = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("claude-app-icon")

    private init() {
        guard !DemoMode.withoutClaudeIcon, let file = Self.file, let data = try? Data(contentsOf: file) else { return }
        image = UIImage(data: data)
    }

    /// Called whenever the app comes to the front; asks the App Store only when no icon is there or it is a month old
    func refresh() async {
        guard !isLoading, !DemoMode.withoutClaudeIcon, let file = Self.file else { return }
        let savedAt = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
        guard image == nil || ClaudeIconLookup.isDue(savedAt: savedAt) else { return }
        isLoading = true
        defer { isLoading = false }
        guard let answer = await Self.load(ClaudeIconLookup.lookupURL),
              let data = await Self.load(ClaudeIconLookup.pictureURL(in: answer)),
              data.count <= ClaudeIconLookup.maxPictureBytes, let picture = UIImage(data: data) else { return }
        image = picture
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    private static func load(_ url: URL?) async -> Data? {
        guard let url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }
}

/// Which app a button belongs to: the app's icon, with a small sign for what the button does
struct AppIconView: View {
    enum App { case own, claude }

    let app: App
    let size: CGFloat
    /// SF Symbol in the corner, e.g. the microphone
    var sign: String?

    @ObservedObject private var claude = ClaudeAppIcon.shared

    var body: some View {
        icon
            .overlay(alignment: .bottomTrailing) {
                if let sign {
                    Image(systemName: sign)
                        .font(.system(size: size * 0.26, weight: .bold))
                        .foregroundStyle(Color.hudBackground)
                        .frame(width: size * 0.46, height: size * 0.46)
                        .background(Color.hudCyan, in: Circle())
                        .overlay(Circle().strokeBorder(Color.hudBackground, lineWidth: 1.5))
                        .offset(x: size * 0.05, y: size * 0.05) // stays inside the round input field
                }
            }
            .contentShape(Rectangle())
    }

    @ViewBuilder
    private var icon: some View {
        switch app {
        case .own:
            // Only the glasses of this app's icon: its lettering cannot be read this small, and both icons are orange
            picture(Image("OwnAppIcon"))
        case .claude:
            if let image = claude.image {
                picture(Image(uiImage: image))
            } else {
                Text(tr("Claude", "클로드"))
                    .font(.system(size: size * 0.32, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Color.hudBackground)
                    .padding(.horizontal, 2)
                    .frame(width: size, height: size)
                    .background(Color.hudCyan, in: shape)
            }
        }
    }

    private func picture(_ image: Image) -> some View {
        image.resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.hudLineStrong, lineWidth: 0.5))
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: size * 0.225, style: .continuous) }
}

import SwiftUI
import UIKit

/// The conversation as in the Claude app: your words in a pale blue bubble on the right, the answer plain on the page.
struct TranscriptView: View {
    let messages: [TranscriptMessage]
    /// What is being heard right now – shown as a bubble that is still being written
    let live: String
    let fileRequest: @MainActor (String) -> URLRequest?

    private static let endId = "end-of-conversation"
    /// All of these are laid out. A lazy list only guesses the height of long texts, and moved to its end it can show an empty page
    /// (probably the user's screenshot of 2027-01-01 21:56; not confirmed)
    private static let page = 40
    @State private var shown = page
    /// So few are on the screen anyway
    private static let fits = 3
    /// Whoever scrolls up to read is not pulled back to the end by every new line
    @State private var follows = true

    private var lastAnswerId: String? { messages.last { $0.role == .assistant }?.id }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    if messages.count > shown {
                        Button(tr("Show earlier messages", "앞의 대화 더 보기")) { shown += Self.page }
                            .font(.body)
                            .frame(minHeight: HUDMetrics.button)
                            .buttonStyle(.press)
                    }
                    ForEach(messages.suffix(shown)) { message in
                        MessageRow(message: message, showsActions: message.id == lastAnswerId, fileRequest: fileRequest)
                            .id(message.id)
                    }
                    if !live.isEmpty { UserBubble(text: live, pending: true) }
                    if lastAnswerId != nil {
                        Text(tr("Claude is AI and can make mistakes.", "Claude는 AI이며 실수할 수 있어요."))
                            .font(.footnote)
                            .foregroundStyle(Color.hudMuted)
                    }
                    Color.clear.frame(height: 1).id(Self.endId)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 14)
            }
            .scrollDismissesKeyboard(.interactively)
            .modifier(ScrolledByHand { follows = false })
            .onAppear { proxy.scrollTo(Self.endId, anchor: .bottom) }
            .onChange(of: messages.last?.id) { _, _ in
                if messages.last?.role == .user { follows = true }
                toEnd(proxy)
            }
            // A streamed answer grows without a new message
            .onChange(of: messages.last?.text) { _, _ in if follows { proxy.scrollTo(Self.endId, anchor: .bottom) } }
            .onChange(of: live) { _, _ in if follows { proxy.scrollTo(Self.endId, anchor: .bottom) } }
            .overlay(alignment: .bottom) {
                if !follows, messages.count > Self.fits {
                    Button {
                        follows = true
                        toEnd(proxy)
                    } label: {
                        Label(tr("To the end", "맨 아래로"), systemImage: "arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.hudBackground)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 46)
                            .background(Color.hudInk, in: Capsule())
                    }
                    .buttonStyle(.press)
                    .padding(.bottom, 10)
                }
            }
        }
    }

    private func toEnd(_ proxy: ScrollViewProxy) {
        guard follows else { return }
        withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(Self.endId, anchor: .bottom) }
    }
}

struct UserBubble: View {
    let text: String
    var pending = false

    var body: some View {
        HStack {
            Spacer(minLength: 56)
            Text(text)
                .font(.body)
                .foregroundStyle(Color.hudInk)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.hudBubble, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .opacity(pending ? 0.6 : 1)
        }
    }
}

struct MessageRow: View {
    let message: TranscriptMessage
    let showsActions: Bool
    let fileRequest: @MainActor (String) -> URLRequest?

    var body: some View {
        switch message.role {
        case .system:
            Text(message.text)
                .font(.footnote)
                .foregroundStyle(Color.hudMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .user:
            UserBubble(text: message.text, pending: !message.delivered)
        case .assistant:
            answer
        }
    }

    private var answer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.hudMuted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(Color.hudInk)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if let picture = message.picture.flatMap(UIImage.init(data:)) {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel(tr("Picture of the book", "책 사진"))
                }
                ForEach(message.attachments) { attachment in
                    AttachmentView(attachment: attachment, request: fileRequest(attachment.path))
                }
                // Names like "phone_action" say nothing to the user
                if !AppFeatures.essentialsOnly, !message.toolCalls.isEmpty {
                    Label(message.toolCalls.joined(separator: ", "), systemImage: "wrench.and.screwdriver")
                        .font(.caption)
                        .foregroundStyle(Color.hudMuted)
                        .lineLimit(1)
                }
                if showsActions, !message.text.isEmpty { AnswerActions(text: message.text) }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Copy and share under the latest answer
private struct AnswerActions: View {
    let text: String
    @State private var copied = false

    var body: some View {
        HStack(spacing: 4) {
            Button {
                UIPasteboard.general.string = text
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            } label: {
                icon(copied ? "checkmark" : "square.on.square")
            }
            .accessibilityLabel(tr("Copy answer", "답변 복사"))
            ShareLink(item: text) { icon("square.and.arrow.up") }
                .accessibilityLabel(tr("Share answer", "답변 공유"))
        }
        .buttonStyle(.press)
        // The icons line up with the text, their touch areas reach further
        .padding(.leading, -12)
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 16))
            .foregroundStyle(Color.hudMuted)
            .frame(width: HUDMetrics.button, height: HUDMetrics.button)
            .contentShape(Rectangle())
    }
}

/// Attachment from Claude: images are loaded with the token and displayed, otherwise just the name.
struct AttachmentView: View {
    let attachment: Attachment
    let request: URLRequest?
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 200, maxHeight: 200)
                    .clipShape(RoundedRectangle(cornerRadius: HUDMetrics.radius))
                    .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius).strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline))
            } else {
                Label(attachment.name, systemImage: attachment.isImage ? "photo" : "paperclip")
                    .font(.hudMono(11))
                    .foregroundStyle(Color.hudInk.opacity(0.85))
            }
        }
        .task(id: attachment.path) {
            guard attachment.isImage, let request,
                  let result = try? await URLSession.shared.data(for: request),
                  (result.1 as? HTTPURLResponse)?.statusCode == 200 else { return }
            image = UIImage(data: result.0)
        }
    }
}

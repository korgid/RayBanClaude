import SwiftUI

/// The text of the book in large letters while it is being read: what is heard right now is marked and stays in view
/// (user, 2027-01-02, on an iPhone SE: the player took the whole screen, two lines of text were left)
struct ReadingPageView: View {
    @ObservedObject var viewModel: SessionViewModel
    @Binding var showsChat: Bool
    /// The user has presbyopia: large from the start, and larger with one tap
    @AppStorage("RayBanClaudeReadingTextSize") private var size = 22.0
    /// Older pages that were asked for
    @State private var more = 0

    private static let sizes = 18.0...36.0
    private static let sizeStep = 2.0
    /// All of these are laid out; a lazy list only guesses heights and jumps
    private static let recent = 3
    private static let earlier = 5
    /// What is heard stands in the upper third, so that the eyes can run ahead
    private static let place = UnitPoint(x: 0.5, y: 0.25)

    private var text: ReadingText { viewModel.readingText }
    private var current: String? { text.now.map { Self.key($0.page, $0.step) } }
    private static func key(_ page: Int, _ step: Int) -> String { "\(page)-\(step)" }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 6) {
                        if text.pages.count > Self.recent + more {
                            Button(tr("Show earlier pages", "앞쪽 더 보기")) { more += Self.earlier }
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(Color.hudViolet)
                                .frame(minHeight: HUDMetrics.button)
                        }
                        ForEach(text.pages.suffix(Self.recent + more)) { page in
                            if let number = page.number {
                                Text(tr("Page \(number)", "\(number)쪽"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color.hudMuted)
                                    .padding(.top, 10)
                                    .padding(.horizontal, 10)
                                    .accessibilityAddTraits(.isHeader)
                            } else if page.id != text.pages.first?.id {
                                Rectangle().fill(Color.hudLineStrong).frame(height: 1).padding(.vertical, 10)
                            }
                            ForEach(Array(page.steps.enumerated()), id: \.offset) { index, step in
                                line(step, page: page.id, index: index).id(Self.key(page.id, index))
                            }
                        }
                        // Room below, so that the last sentence can stand as high as the others
                        Color.clear.frame(height: 120)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                }
                .modifier(ScrolledByHand { viewModel.followsText = false })
                .onAppear { go(proxy, animated: false) }
                .onChange(of: current) { _, _ in go(proxy) }
                .onChange(of: size) { _, _ in go(proxy, animated: false) }
                .onChange(of: viewModel.followsText) { _, follows in if follows { go(proxy) } }
                // Whoever reads further up keeps the lines under the eyes
                .onChange(of: text.pages.count) { _, _ in more = viewModel.followsText ? 0 : more + 1 }
                .overlay(alignment: .bottom) {
                    if !viewModel.followsText, current != nil {
                        Button { viewModel.followsText = true } label: {
                            Label(tr("Back to the voice", "지금 읽는 곳으로"), systemImage: "arrow.up.and.down.text.horizontal")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Color.hudBackground)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 46)
                                .background(Color.hudInk, in: Capsule())
                        }
                        .padding(.bottom, 10)
                    }
                }
            }
        }
        .buttonStyle(.press)
    }

    private var header: some View {
        HStack(spacing: 0) {
            Text(place)
                .font(.system(size: 16, weight: .semibold).monospacedDigit())
                .foregroundStyle(Color.hudInk)
                .lineLimit(1)
            Spacer()
            letter(15, tr("Smaller letters", "글씨 작게"), by: -Self.sizeStep)
            letter(23, tr("Larger letters", "글씨 크게"), by: Self.sizeStep)
            Button { showsChat = true } label: {
                Text(tr("Chat", "대화")).font(.system(size: 16, weight: .medium)).foregroundStyle(Color.hudViolet)
                    .frame(minWidth: 52, minHeight: HUDMetrics.button)
                    .contentShape(Rectangle())
            }
            .accessibilityHint(tr("Shows the conversation instead of the text", "글 대신 대화를 보여 줘요"))
        }
        .padding(.leading, 20)
        .padding(.trailing, 8)
    }

    private var place: String {
        guard let place = viewModel.pagePlace, place.steps > 0 else { return tr("Read so far", "지금까지 읽은 글") }
        return [place.page.map { tr("Page \($0)", "\($0)쪽") }, "\(min(place.step + 1, place.steps))/\(place.steps)"].compactMap { $0 }.joined(separator: " · ")
    }

    private func letter(_ points: CGFloat, _ name: String, by step: Double) -> some View {
        Button { size = min(max(size + step, Self.sizes.lowerBound), Self.sizes.upperBound) } label: {
            Text(tr("A", "가")).font(.system(size: points, weight: .medium)).foregroundStyle(Color.hudInk)
                .frame(width: HUDMetrics.button, height: HUDMetrics.button)
                .contentShape(Rectangle())
        }
        .disabled(!Self.sizes.contains(size + step))
        .accessibilityLabel(name)
    }

    /// A tap on a line of the open page reads on from there
    private func line(_ step: PagePlace.Step, page: Int, index: Int) -> some View {
        let isNow = text.now?.page == page && text.now?.step == index
        return Text(step.text)
            .font(.system(size: step.isNote ? size - 2 : size, weight: isNow ? .semibold : .regular))
            .foregroundStyle(Color.hudInk)
            .lineSpacing(size * 0.3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isNow ? Color.hudViolet.opacity(0.2) : step.isNote ? Color.hudFill : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .leading) {
                if isNow { Capsule().fill(Color.hudViolet).frame(width: 4).padding(.vertical, 8) }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                guard text.now?.page == page else { return }
                viewModel.movePage(to: index)
            }
            .accessibilityAddTraits(isNow ? .isSelected : [])
    }

    private func go(_ proxy: ScrollViewProxy, animated: Bool = true) {
        guard viewModel.followsText, let current else { return }
        withAnimation(animated ? .easeInOut(duration: 0.35) : nil) { proxy.scrollTo(current, anchor: Self.place) }
    }
}

/// The finger moves the text, not the app
private struct ScrolledByHand: ViewModifier {
    let action: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, phase in if phase == .interacting { action() } }
        } else {
            content.simultaneousGesture(DragGesture(minimumDistance: 20).onChanged { _ in action() })
        }
    }
}

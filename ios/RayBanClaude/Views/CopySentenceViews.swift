import SwiftUI

/// Title of the book that is being read, typed once; it stands beside every sentence copied from then on
private struct BookTitleField: View {
    @AppStorage(SessionViewModel.copyBookKey) private var book = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tr("Book I am reading", "지금 읽는 책")).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.hudMuted)
            TextField(tr("Title (optional)", "책 제목 (안 적어도 돼요)"), text: $book)
                .font(.system(size: 19))
                .submitLabel(.done)
                .frame(minHeight: HUDMetrics.button)
        }
    }
}

/// The pages that were read, in large letters: a tap on a sentence has it dictated. Nothing of it goes to Claude
struct CopyPickView: View {
    @ObservedObject var viewModel: SessionViewModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("RayBanClaudeReadingTextSize") private var size = 22.0
    @State private var pages: [CopySentence.Page] = []
    @State private var hasShown = false

    private static let lookAgain: UInt64 = 1_000_000_000
    private static func key(_ page: Int, _ index: Int) -> String { "\(page)-\(index)" }

    var body: some View {
        let last = viewModel.lastHeardSentence
        ScrollViewReader { proxy in
            List {
                Section {
                    Text(tr("Tap the sentence you want to copy. I dictate it slowly.", "필사할 문장을 누르세요. 천천히 불러 드릴게요."))
                        .font(.system(size: 19, weight: .medium))
                    Button { pick(.ours) } label: {
                        Label(tr("Minja picks one (about 1 cent)", "민자가 골라 주기 (약 1센트)"), systemImage: "sparkles").font(.system(size: 19)).frame(minHeight: HUDMetrics.button)
                    }
                    .disabled(pages.isEmpty)
                    BookTitleField()
                }
                if pages.isEmpty {
                    Text(tr("No text yet. It appears here as soon as a page has been photographed and read.", "아직 글이 없어요. 쪽을 찍고 글을 읽어 내면 여기에 나와요.")).font(.system(size: 19))
                }
                // The open page first
                ForEach(pages.reversed()) { page in
                    Section(page.number.map { tr("Page \($0)", "\($0)쪽") } ?? tr("Page", "펼친 쪽")) {
                        ForEach(Array(page.sentences.enumerated()), id: \.offset) { index, sentence in
                            Button { pick(.sentence(sentence, page: page.number)) } label: {
                                Text(sentence)
                                    .font(.system(size: size, weight: sentence == last ? .semibold : .regular))
                                    .lineSpacing(size * 0.25)
                                    .foregroundStyle(Color.hudInk)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 6)
                            }
                            .listRowBackground(sentence == last ? Color.hudViolet.opacity(0.2) : nil)
                            .id(Self.key(page.id, index))
                        }
                    }
                }
            }
            .task {
                // The text may still be on its way
                while !Task.isCancelled {
                    let now = viewModel.copyPages()
                    if now != pages { pages = now }
                    if !hasShown, !now.isEmpty {
                        hasShown = true
                        try? await Task.sleep(nanoseconds: Self.lookAgain / 4) // laid out first
                        if let last, let page = now.last(where: { $0.sentences.contains(last) }), let index = page.sentences.firstIndex(of: last) {
                            withAnimation { proxy.scrollTo(Self.key(page.id, index), anchor: .center) }
                        }
                    }
                    try? await Task.sleep(nanoseconds: Self.lookAgain)
                }
            }
        }
        .navigationTitle(tr("Copy a sentence", "필사할 문장 고르기"))
    }

    private func pick(_ choice: SessionViewModel.CopyPick) {
        viewModel.copyPick = choice
        dismiss() // it is dictated as soon as this page is gone
    }
}

/// What has been copied so far, to be read again
struct CopiedSentencesView: View {
    @ObservedObject var store: CopyStore
    @State private var editing: CopiedSentence?
    @State private var title = ""

    var body: some View {
        List {
            Section { BookTitleField() }
            if store.all.isEmpty {
                Text(tr("Nothing copied yet. Press “Copy” while reading, or say “필사하자”.", "아직 필사한 문장이 없어요. 독서 중에 필사 버튼을 누르거나 “필사하자”라고 해 보세요.")).font(.system(size: 19))
            }
            ForEach(store.all) { one in
                VStack(alignment: .leading, spacing: 8) {
                    Text(one.text).font(.system(size: 22)).lineSpacing(6).foregroundStyle(Color.hudInk).textSelection(.enabled)
                    HStack(spacing: 14) {
                        Text([one.source, one.at.formatted(date: .abbreviated, time: .omitted)].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 15)).foregroundStyle(Color.hudMuted)
                        Spacer()
                        Button {
                            title = one.book ?? ""
                            editing = one
                        } label: { Image(systemName: "pencil").frame(width: 32, height: HUDMetrics.button) }
                            .accessibilityLabel(tr("Change the title", "책 제목 고치기"))
                        ShareLink(item: one.shared) { Image(systemName: "square.and.arrow.up").frame(width: 32, height: HUDMetrics.button) }
                            .accessibilityLabel(tr("Share", "공유하기"))
                    }
                    .buttonStyle(.pressTinted)
                }
                .padding(.vertical, 4)
                .swipeActions { Button(tr("Delete", "지우기"), role: .destructive) { store.remove(one.id) } }
            }
        }
        .navigationTitle(tr("Copied sentences", "필사한 문장"))
        .toolbar {
            if !store.all.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { ShareLink(item: store.all.map(\.shared).joined(separator: "\n\n")) }
            }
        }
        .alert(tr("Title of the book", "책 제목"), isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { one in
            TextField(tr("Title", "책 제목"), text: $title)
            Button(tr("Save", "저장")) { store.rename(one.id, book: title.trimmingCharacters(in: .whitespacesAndNewlines)) }
            Button(tr("Cancel", "취소"), role: .cancel) {}
        }
    }
}

import SwiftUI

/// The notebooks (diary, interests, study, words, inspection): read, share as text, delete
struct NotebookView: View {
    @ObservedObject var store: NotebookStore
    let korean: Bool
    @State private var book: NotebookStore.Book = .diary

    var body: some View {
        let entries = Array(store.entries(in: book).reversed())
        List {
            Picker("", selection: $book) {
                ForEach(NotebookStore.Book.allCases) { book in
                    Text(book.title(korean: korean)).tag(book)
                }
            }
            .pickerStyle(.segmented)
            .hudSection()

            if entries.isEmpty {
                Text(korean ? "아직 적힌 내용이 없어요. 말로 “일기에 적어 줘”, “점검 기록 남겨 줘”처럼 부탁해 보세요."
                            : "Nothing here yet. Ask by voice, e.g. “add this to my diary”.")
                    .foregroundStyle(.secondary)
                    .hudSection()
            }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.created.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    Text(entry.text).textSelection(.enabled)
                }
                .hudSection()
            }
            .onDelete { offsets in
                store.remove(ids: Set(offsets.map { entries[$0].id }))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.hudBackground)
        .navigationTitle(korean ? "노트" : "Notebooks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ShareLink(item: store.export(book, korean: korean)) }
        }
    }
}

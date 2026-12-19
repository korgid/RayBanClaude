import SwiftUI

/// Saved meeting records: read, share as text, delete
struct MeetingsView: View {
    @ObservedObject var store: MeetingStore
    let korean: Bool

    var body: some View {
        List {
            if store.records.isEmpty {
                Text(korean ? "저장된 회의 기록이 없어요." : "No meeting records yet.")
                    .foregroundStyle(.secondary)
                    .hudSection()
            }
            ForEach(store.records) { record in
                NavigationLink {
                    MeetingRecordView(record: record, korean: korean)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.start.formatted(date: .abbreviated, time: .shortened))
                        Text(caption(record)).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .hudSection()
            }
            .onDelete { store.remove(at: $0) }
        }
        .scrollContentBackground(.hidden)
        .background(Color.hudBackground)
        .navigationTitle(korean ? "회의 기록" : "Meeting records")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func caption(_ record: MeetingRecord) -> String {
        let minutes = max(1, Int(record.end.timeIntervalSince(record.start) / 60))
        let notes = record.lines.filter { $0.kind != .heard }.count
        return korean ? "\(minutes)분 · 설명·확인 \(notes)건" : "\(minutes) min · \(notes) notes"
    }
}

private struct MeetingRecordView: View {
    let record: MeetingRecord
    let korean: Bool

    var body: some View {
        let text = record.text(korean: korean)
        ScrollView {
            Text(text)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .background(Color.hudBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ShareLink(item: text) }
        }
    }
}

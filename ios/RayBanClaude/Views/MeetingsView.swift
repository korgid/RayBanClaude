import SwiftUI

/// Saved meeting records: read, share as text, delete
struct MeetingsView: View {
    @ObservedObject var store: MeetingStore
    let korean: Bool
    let makeSummary: @MainActor (MeetingRecord) async -> Bool

    var body: some View {
        List {
            if store.records.isEmpty {
                Text(korean ? "저장된 회의 기록이 없어요." : "No meeting records yet.")
                    .foregroundStyle(.secondary)
                    .hudSection()
            }
            ForEach(store.records) { record in
                NavigationLink {
                    MeetingRecordView(store: store, opened: record, korean: korean, makeSummary: makeSummary)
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
        .hudList()
        .navigationTitle(korean ? "회의 기록" : "Meeting records")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func caption(_ record: MeetingRecord) -> String {
        let minutes = max(1, Int(record.end.timeIntervalSince(record.start) / 60))
        let notes = record.lines.filter { $0.kind == .term || $0.kind == .fact }.count
        return korean ? "\(minutes)분 · 설명·확인 \(notes)건" : "\(minutes) min · \(notes) notes"
    }
}

private struct MeetingRecordView: View {
    @ObservedObject var store: MeetingStore
    let opened: MeetingRecord
    let korean: Bool
    let makeSummary: @MainActor (MeetingRecord) async -> Bool
    @State private var isMaking = false
    @State private var failed = false

    /// The summary may arrive while the record is open
    private var record: MeetingRecord { store.records.first { $0.id == opened.id } ?? opened }

    var body: some View {
        let text = record.text(korean: korean)
        ScrollView {
            if record.summary?.isEmpty ?? true, record.heardSomething {
                VStack(alignment: .leading, spacing: 6) {
                    Button(korean ? (isMaking ? "요약을 쓰고 있어요" : "요약 만들기") : (isMaking ? "Writing the summary" : "Make the summary")) {
                        (isMaking, failed) = (true, false)
                        Task {
                            failed = !(await makeSummary(record))
                            isMaking = false
                        }
                    }
                    .buttonStyle(.pressTinted)
                    .disabled(isMaking)
                    Text(korean ? (failed ? "지금은 만들지 못했어요. 이미 쓰고 있거나, 인터넷 연결이나 API 한도 때문일 수 있어요." : "한 시간 회의에 약 5센트가 들어요.")
                         : (failed ? "Not possible right now: it may be written already, or the connection or the limit is in the way." : "About 5 cents for an hour of talk."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top])
            }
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

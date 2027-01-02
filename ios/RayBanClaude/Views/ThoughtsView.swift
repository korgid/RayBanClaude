import SwiftUI

/// What was thought and how long one could stay with a thing: to read, share and delete
struct ThoughtsView: View {
    @State private var thoughts: [Thought] = []
    @State private var focus: [FocusLog.Entry] = []
    @State private var told = ""

    var body: some View {
        List {
            Section(tr("So far", "지금까지")) {
                Text(told.isEmpty ? tr("Nothing yet. Start in the menu.", "아직 없어요. “집중 시작”이나 “생각 훈련 시작”이라고 말해 보세요.") : told)
                    .font(.subheadline).lineSpacing(4).foregroundStyle(Color.hudInk)
            }
            .hudSection()
            if !thoughts.isEmpty {
                Section(tr("Thoughts", "생각 훈련")) {
                    ForEach(thoughts) { thought in
                        NavigationLink { page(thought) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(thought.question).lineLimit(2).foregroundStyle(Color.hudInk)
                                Text(thought.at.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Color.hudMuted)
                            }
                        }
                    }
                    .onDelete { places in
                        var book = ThoughtBook.stored
                        places.map { thoughts[$0].id }.forEach { book.remove($0) }
                        ThoughtBook.stored = book
                        refresh()
                    }
                }
                .hudSection()
            }
            if !focus.isEmpty {
                Section(tr("Concentrating", "집중 시간")) {
                    ForEach(Array(focus.enumerated()), id: \.offset) { _, entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(entry.goal.isEmpty ? tr("No goal named", "목표 없이") : entry.goal).lineLimit(2).foregroundStyle(Color.hudInk)
                            Text(caption(entry)).font(.caption).foregroundStyle(Color.hudMuted)
                        }
                    }
                }
                .hudSection()
            }
        }
        .navigationTitle(tr("Concentrating and thinking", "집중·생각 기록"))
        .onAppear(perform: refresh)
    }

    private static let shownStretches = 50

    private func refresh() {
        if DemoMode.isActive { return showDemo() }
        let (book, log) = (ThoughtBook.stored, FocusLog.stored)
        thoughts = book.thoughts.reversed()
        focus = log.entries.suffix(Self.shownStretches).reversed()
        told = [log.told(at: Date()), book.told].compactMap { $0 }.joined(separator: " ")
    }

    private func showDemo() {
        var one = Thought(at: Date(), question: "친구가 빌려 간 책을 잃어버리고 새 책을 사 왔어요. 밑줄 그은 내 책과 새 책은 같은 책일까요?", skill: .otherEyes)
        one.turns = [.init(step: .opinion, asked: "", said: "같은 책은 아니라고 생각해요.", mark: nil)]
        thoughts = [one]
        focus = [.init(at: Date(), goal: "책 열 쪽 읽기", planned: 20, minutes: 22, drift: .few)]
        told = "지난 7일 동안 4번, 모두 75분 집중하셨어요. 생각 훈련을 1번 하셨어요."
    }

    private func caption(_ entry: FocusLog.Entry) -> String {
        let length = entry.minutes >= entry.planned ? tr("\(entry.minutes) min", "\(entry.minutes)분")
                                                    : tr("\(entry.minutes) of \(entry.planned) min", "\(entry.planned)분 가운데 \(entry.minutes)분")
        let wandering = entry.drift.map { tr("wandering: \($0.english)", "딴생각 \($0.korean)") }
        return [entry.at.formatted(date: .abbreviated, time: .shortened), length, wandering].compactMap { $0 }.joined(separator: " · ")
    }

    private func page(_ thought: Thought) -> some View {
        ScrollView {
            Text(thought.text).font(.body).lineSpacing(5).textSelection(.enabled).foregroundStyle(Color.hudInk)
                .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .background(Color.hudBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { ShareLink(item: thought.text) } }
    }
}

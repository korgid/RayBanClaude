import SwiftUI
import UIKit

/// View and manage memory: delete entries, add your own, import from the Claude app.
struct MemoryView: View {
    @ObservedObject var memory: MemoryStore
    @Binding var enabled: Bool

    @State private var newFact = ""
    @State private var showImport = false
    @State private var confirmClear = false

    var body: some View {
        List {
            Group {
                Section {
                    Toggle(tr("Claude remembers things about you", "Claude가 나에 대해 기억하기"), isOn: $enabled)
                } footer: {
                    Text(tr("Say something like \"Hey Claude, remember that my daughter's name is Mia\" – or Claude will note on its own what is important long-term. \"Forget about …\" removes it again. The list is stored only on this iPhone and is sent to Claude at the start of every conversation.", "“AI 클로드, 우리 딸 이름은 미아야, 기억해 줘”처럼 말하세요. 오래 두고 쓸 중요한 내용은 Claude가 스스로 적어 두기도 해요. “… 잊어 줘”라고 하면 지워요. 목록은 이 아이폰에만 저장되고, 대화를 시작할 때마다 Claude에게 전달돼요."))
                }

                if enabled {
                    Section {
                        Button {
                            showImport = true
                        } label: {
                            Label(tr("Import from the Claude app", "Claude 앱에서 가져오기"), systemImage: "square.and.arrow.down.on.square")
                        }
                        HStack {
                            TextField(tr("Add your own, e.g. \"Drinks espresso without sugar\"", "직접 추가 (예: 에스프레소는 설탕 없이 마심)"), text: $newFact)
                                .submitLabel(.done)
                                .onSubmit(addFact)
                            Button(tr("Remember", "기억하기"), action: addFact)
                                .disabled(MemoryStore.clean(newFact).isEmpty)
                        }
                    }

                    Section {
                        if memory.items.isEmpty {
                            Text(tr("Nothing remembered yet.", "아직 기억한 내용이 없어요.")).foregroundStyle(Color.hudMuted)
                        }
                        ForEach(memory.items.reversed()) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.text)
                                Text(item.created, format: .dateTime.day().month().year())
                                    .font(.hudMono(10)).foregroundStyle(Color.hudMuted)
                            }
                        }
                        .onDelete { offsets in
                            // Display is reversed (newest on top) → convert indices back
                            let count = memory.items.count
                            memory.remove(at: IndexSet(offsets.map { count - 1 - $0 }))
                        }
                    } header: {
                        HUDLabel(tr("Remembered (\(memory.items.count))", "기억한 내용 (\(memory.items.count))"))
                    } footer: {
                        Text(tr("Swipe left to delete.", "왼쪽으로 밀어 삭제해요."))
                    }

                    if !memory.items.isEmpty {
                        Section {
                            Button(tr("Forget everything", "모두 잊기"), role: .destructive) { confirmClear = true }
                        }
                    }
                }
            }
            .hudSection()
        }
        .navigationTitle(tr("Memory", "기억"))
        .hudList()
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showImport) { MemoryImportView(memory: memory) }
        .confirmationDialog(tr("Really delete all \(memory.items.count) entries?", "\(memory.items.count)개를 모두 삭제할까요?"), isPresented: $confirmClear, titleVisibility: .visible) {
            Button(tr("Forget everything", "모두 잊기"), role: .destructive) { memory.clear() }
        }
    }

    private func addFact() {
        guard memory.add(newFact) != nil else { return }
        newFact = ""
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// Import from the official Claude app: there you ask Claude for a summary
/// and paste it here. (There is no interface for reading the chats directly.)
struct MemoryImportView: View {
    @ObservedObject var memory: MemoryStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var copied = false

    static let prompt = tr("Summarize in short bullet points what you permanently know about me from our previous chats: names, family, job, preferences, plans, important appointments. One line per point, no introduction.", "지금까지 나눈 대화에서 나에 대해 오래 기억하고 있는 내용을 짧은 항목으로 정리해 줘: 이름, 가족, 직업, 선호, 계획, 중요한 일정. 한 줄에 하나씩, 머리말 없이.")

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    step(1, tr("Open the Claude app (or claude.ai) and send Claude this question:", "Claude 앱(또는 claude.ai)을 열고 Claude에게 이 질문을 보내세요:"))
                    Text(Self.prompt)
                        .font(.callout)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.hudBackground.opacity(0.7), in: RoundedRectangle(cornerRadius: HUDMetrics.radius))
                        .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius)
                            .strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline))
                    Button {
                        UIPasteboard.general.string = Self.prompt
                        copied = true
                    } label: {
                        Label(copied ? tr("Copied ✓", "복사됨 ✓") : tr("Copy question", "질문 복사"), systemImage: "doc.on.doc")
                    }
                    step(2, tr("Copy Claude's answer and paste it below.", "Claude의 답을 복사해 아래에 붙여 넣으세요."))
                } header: {
                    HUDLabel(tr("How it works", "사용 방법"))
                } footer: {
                    Text(tr("Even easier on the PC: the Claude desktop app is linked with Meta Adventurer Claude. Just say \"Transfer what you know about me to the glasses\" there – Claude writes it straight here.", "PC에서는 더 쉬워요. Claude 데스크톱 앱이 Meta Adventurer Claude와 연결되어 있으면 “나에 대해 아는 내용을 안경으로 옮겨 줘”라고 말하면 돼요."))
                }
                .hudSection()

                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 160)
                        .scrollContentBackground(.hidden)
                    // PasteButton pastes without the "Allow Paste?" prompt
                    PasteButton(payloadType: String.self) { strings in
                        if let pasted = strings.first { text = pasted }
                    }
                } header: {
                    HUDLabel(tr("Claude's answer", "Claude의 답"))
                } footer: {
                    Text(tr("Each line becomes an entry. Skim through and delete anything Claude shouldn't know – everything stays only on this iPhone.", "한 줄이 항목 하나가 돼요. 훑어보고 Claude가 몰라도 되는 내용은 지우세요. 모든 내용은 이 아이폰에만 남아요."))
                }
                .hudSection()
            }
            .hudList()
            .navigationTitle(tr("From the Claude app", "Claude 앱에서 가져오기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Cancel", "취소")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("Import", "가져오기")) {
                        _ = memory.importLines(text)
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            HUDStepBadge(number: number)
            Text(text)
        }
    }
}

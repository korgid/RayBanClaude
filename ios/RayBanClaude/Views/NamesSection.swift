import SwiftUI

/// Settings → Names: what the user calls this app and the Claude app. This app follows at once; Siri listens for the
/// name of the shortcut, so each name has a button that leads to its shortcut, with the new name already copied.
struct NamesSection: View {
    @ObservedObject var viewModel: SessionViewModel
    @State private var own = ""
    @State private var claude = ""
    @Environment(\.openURL) private var openURL

    private var config: ClaudeConfig { viewModel.config }
    private var changed: Bool { CallNames.tidy(own) != config.ownName || CallNames.tidy(claude) != config.talkShortcut }
    private var trouble: String? { trouble(own, other: claude) ?? trouble(claude, other: own) }

    var body: some View {
        Section {
            field(tr("This app", "우리 앱 이름"), CallNames.defaultOwn, $own)
            field(tr("Claude app", "클로드 이름"), CallNames.defaultClaude, $claude)
            if changed {
                Button(tr("Use these names", "이 이름으로 바꾸기"), action: apply).disabled(trouble != nil)
                if let trouble { Text(trouble).font(.footnote).foregroundStyle(Color.hudBad) }
            } else {
                shortcutMenu(config.ownName, former: config.formerOwnName)
                shortcutMenu(config.talkShortcut, former: config.formerTalkShortcut)
            }
        } header: {
            HUDLabel(tr("Names", "부르는 이름"))
        } footer: {
            FoldedNote(tr("This app follows a new name at once. Siri listens for the name of the shortcut: open the shortcut with the button, tap its name at the top, choose Rename and paste – the new name is copied already.",
                    "우리 앱은 새 이름을 바로 알아들어요. 시리는 단축어 이름을 듣기 때문에 단축어 이름도 한 번 바꿔야 해요. 위 버튼으로 단축어를 열고, 맨 위 이름을 눌러 “이름 변경”을 고른 뒤 붙여넣으세요. 새 이름은 미리 복사해 둬요."))
        }
        .onAppear {
            (own, claude) = (config.ownName, config.talkShortcut)
        }
    }

    private func field(_ title: String, _ standard: String, _ text: Binding<String>) -> some View {
        LabeledContent(title) {
            TextField(standard, text: text).multilineTextAlignment(.trailing).autocorrectionDisabled().submitLabel(.done)
        }
    }

    /// The shortcut may still have its former name, so both are offered
    private func shortcutMenu(_ name: String, former: String) -> some View {
        Menu {
            ForEach(former.isEmpty || former == name ? [name] : [former, name], id: \.self) { title in
                Button(tr("Open the shortcut “\(title)”", "‘\(title)’ 단축어 열기")) {
                    UIPasteboard.general.string = name
                    if let url = CallNames.shortcutPage(title) { openURL(url) }
                }
            }
        } label: {
            Label(tr("Siri: rename to “\(name)”", "시리 단축어를 ‘\(name)’ 이름으로 바꾸기"), systemImage: "square.and.pencil")
        }
    }

    private func trouble(_ name: String, other: String) -> String? {
        switch CallNames.problem(name, other: other) {
        case nil: return nil
        case .length: return tr("A name has 2 to \(CallNames.longest) letters.", "이름은 2~\(CallNames.longest)글자로 적어 주세요.")
        case .taken: return tr("The two names have to differ.", "두 이름은 서로 달라야 해요.")
        case .command: return tr("“\(name)” is a command already.", "“\(CallNames.tidy(name))”은(는) 이미 명령으로 쓰는 말이라 이름으로 쓸 수 없어요.")
        }
    }

    private func apply() {
        var new = config
        if CallNames.tidy(own) != new.ownName { (new.formerOwnName, new.ownName) = (new.ownName, CallNames.tidy(own)) }
        if CallNames.tidy(claude) != new.talkShortcut { (new.formerTalkShortcut, new.talkShortcut) = (new.talkShortcut, CallNames.tidy(claude)) }
        viewModel.config = new
        (own, claude) = (new.ownName, new.talkShortcut)
    }
}

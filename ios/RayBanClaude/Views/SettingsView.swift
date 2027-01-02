import SwiftUI
import AVFoundation

struct SettingsView: View {
    @ObservedObject var viewModel: SessionViewModel
    @ObservedObject var costTracker: CostTracker
    @ObservedObject var rayBanManager: RayBanManager
    @ObservedObject var modeManager: ModeManager
    @ObservedObject private var playlists = YouTubePlaylists.shared
    @Environment(\.dismiss) private var dismiss

    @State private var portText = ""
    @State private var testResult: (ok: Bool, text: String)?
    @State private var isTesting = false
    @State private var showRayBanInstructions = false
    @State private var showAddCustomMode = false

    private let accent = Color.hudCyan

    // Changed here, and counted only after "저장" (user, 2027-01-01), so that the user sees whether the app has taken it over
    @State private var draft: ClaudeConfig
    @State private var base: ClaudeConfig
    @State private var draftSource: FrameSourceType
    @State private var baseSource: FrameSourceType
    @State private var asksToSave = false
    @State private var saved: String?
    @State private var path: [SettingsPage] = DemoMode.settingsPath
    /// Unfolded in the list
    @State private var open: SettingsPage? = DemoMode.settingsOpen

    init(viewModel: SessionViewModel, costTracker: CostTracker, rayBanManager: RayBanManager, modeManager: ModeManager) {
        self.viewModel = viewModel
        self.costTracker = costTracker
        self.rayBanManager = rayBanManager
        self.modeManager = modeManager
        _draft = State(initialValue: viewModel.config)
        _base = State(initialValue: viewModel.config)
        _draftSource = State(initialValue: viewModel.activeFrameSource)
        _baseSource = State(initialValue: viewModel.activeFrameSource)
    }

    private var hasChanges: Bool { draft != base || draftSource != baseSource }

    private func saveChanges() {
        guard hasChanges else { return }
        let isReading = viewModel.reading != nil
        viewModel.save(draft, source: draftSource)
        takeOver()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let line = isReading ? tr("Saved. It counts for this reading already.", "저장했어요. 지금 하는 독서에 바로 적용했어요.") : tr("Saved. The app works this way from now on.", "저장했어요. 이제부터 이대로 작동해요.")
        saved = line
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if saved == line { saved = nil }
        }
    }

    /// The copy is what the app really works with
    private func takeOver() {
        (draft, base) = (viewModel.config, viewModel.config)
        (draftSource, baseSource) = (viewModel.activeFrameSource, viewModel.activeFrameSource)
    }

    private func close() {
        if hasChanges { asksToSave = true } else { dismiss() }
    }

    /// Below every page of the settings, so that it cannot be overlooked
    @ViewBuilder
    private var saveBar: some View {
        if hasChanges {
            HStack(spacing: 10) {
                Text(tr("Not saved yet", "바꾼 것이 아직 저장되지 않았어요")).font(.footnote).foregroundStyle(Color.hudInk).frame(maxWidth: .infinity, alignment: .leading)
                Button(tr("Undo", "되돌리기"), action: takeOver).buttonStyle(HUDButtonStyle())
                Button(tr("Save", "저장"), action: saveChanges).buttonStyle(HUDButtonStyle(filled: true))
            }
            .tint(.hudCyan)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Color.hudPanel)
        } else if let notice = viewModel.notice {
            // The main screen's line for notices lies behind this sheet: a button seemed to do nothing
            Text(notice)
                .font(.footnote.weight(.medium)).foregroundStyle(Color.hudInk)
                .frame(maxWidth: .infinity).padding(.horizontal, 16).padding(.vertical, 14)
                .background(Color.hudPanel)
        } else if let saved {
            Label(saved, systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.medium)).foregroundStyle(Color.hudOK)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(Color.hudPanel)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            pages
            saveBar
        }
        .background(HUDBackdrop().ignoresSafeArea())
        .interactiveDismissDisabled(hasChanges)
        .confirmationDialog(tr("Save the changes?", "바꾼 설정을 저장할까요?"), isPresented: $asksToSave, titleVisibility: .visible) {
            Button(tr("Save and close", "저장하고 닫기")) { saveChanges(); dismiss() }
            Button(tr("Close without saving", "저장하지 않고 닫기"), role: .destructive) { takeOver(); dismiss() }
            Button(tr("Go on changing", "계속 바꾸기"), role: .cancel) {}
        }
        // Changed by voice or by the app itself meanwhile: both count
        .onChange(of: viewModel.config) { _, live in
            draft = draft == base ? live : live.taking(changesFrom: base, to: draft)
            base = live
        }
        .onChange(of: viewModel.activeFrameSource) { _, live in
            if draftSource == baseSource { draftSource = live }
            baseSource = live
        }
        // Closed by something else (a route that opens, the camera page)
        .onDisappear { if hasChanges { viewModel.notice = tr("The settings were closed without saving.", "설정을 저장하지 않고 닫아서 바뀐 것이 없어요.") } }
    }

    private var pages: some View {
        NavigationStack(path: $path) {
            ScrollViewReader { scroll in
                List {
                    Group {
                        if let alarm {
                            Section { NavigationLink(value: alarm.page) { Label(alarm.line, systemImage: "exclamationmark.triangle.fill").font(.headline).foregroundStyle(Color.hudWarn).padding(.vertical, 6) } }
                        }
                        // What is used every day; nothing technical. A tap unfolds what belongs to it, one at a time (user, 2027-01-01)
                        // Looks like the settings of the Claude app (picture by the user): white groups, thin icons, the value on the right
                        ForEach(SettingsPage.groups, id: \.self) { group in
                            if let open, let at = group.firstIndex(of: open) {
                                Section { ForEach(group[...at]) { head($0, scroll) } }
                                content(of: open)
                                if at + 1 < group.count { Section { ForEach(group[(at + 1)...]) { head($0, scroll) } } }
                            } else {
                                Section { ForEach(group) { head($0, scroll) } }
                            }
                        }
                    }
                    .hudSection()
                }
                .listStyle(.insetGrouped)
                .listSectionSpacing(20)
            }
            .navigationTitle(tr("Settings", "설정"))
            .navigationBarTitleDisplayMode(.inline)
            .hudList()
            .navigationDestination(for: SettingsPage.self) { page in
                List { Group { content(of: page) }.hudSection() }
                    .listStyle(.insetGrouped)
                    .hudList()
                    .navigationTitle(page.title)
                    .navigationBarTitleDisplayMode(.inline)
            }
            .sheet(isPresented: $showRayBanInstructions) { RayBanInstructionsView() }
            .sheet(isPresented: $showAddCustomMode) { AddCustomModeView(modeManager: modeManager) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: close) { Image(systemName: "xmark") }.accessibilityLabel(tr("Close", "닫기"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("Save", "저장"), action: saveChanges).fontWeight(.semibold).disabled(!hasChanges)
                }
            }
            .onAppear { portText = String(draft.gatewayPort) }
        }
        // Presbyopia: never smaller than this, larger when the iPhone is set so
        .dynamicTypeSize(.xLarge ... .accessibility5)
    }

    private func label(_ page: SettingsPage) -> some View {
        HStack(spacing: 18) {
            Image(systemName: page.icon).font(.system(size: 21, weight: .regular)).foregroundStyle(Color.hudInk).frame(width: 28)
            Text(page.title).font(.body.weight(.medium)).foregroundStyle(Color.hudInk)
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer(minLength: 8)
            if let value = value(of: page) { Text(value).foregroundStyle(Color.hudMuted).lineLimit(1) }
        }
        .padding(.vertical, 5)
    }

    private func row(_ page: SettingsPage) -> some View { NavigationLink(value: page) { label(page) } }

    private func head(_ page: SettingsPage, _ scroll: ScrollViewProxy) -> some View {
        Button {
            withAnimation { open = open == page ? nil : page }
            guard open == page else { return }
            // What was open above has closed: the one that was tapped stays in sight
            Task {
                try? await Task.sleep(nanoseconds: 350_000_000)
                withAnimation { scroll.scrollTo(page, anchor: .top) }
            }
        } label: {
            HStack {
                label(page)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.hudMuted).rotationEffect(.degrees(open == page ? 90 : 0))
            }
            .contentShape(Rectangle())
        }
        .id(page)
        .accessibilityValue(open == page ? tr("open", "펼쳐짐") : tr("closed", "접힘"))
    }

    /// What is chosen right now, so that nobody has to open a page to see it
    private func value(of page: SettingsPage) -> String? {
        switch page {
        case .glasses: return draftSource == .iPhone ? tr("iPhone", "아이폰") : nil
        case .readAloud: return tr(draft.readingStyle.english, draft.readingStyle.korean)
        case .readExplain: return explains ? tr(draft.readingLevel.english, draft.readingLevel.korean) : tr("none", "안 함")
        case .readPhotos: return draftSource.title
        case .readKept: return draft.readingKeeps ? tr("kept", "저장") : tr("not kept", "저장 안 함")
        case .screen: return draft.appearanceMode == .light ? tr("Light", "밝게") : draft.appearanceMode == .dark ? tr("Dark", "어둡게") : nil
        case .api: return CostTracker.usd(costTracker.monthUSD)
        default: return nil
        }
    }

    @ViewBuilder
    private func content(of page: SettingsPage) -> some View {
        switch page {
        case .reading: Section { ForEach(SettingsPage.book) { row($0) } }
        case .readAloud: readAloudSection
        case .readExplain: readExplainSection
        case .readPhotos: readPhotosSection
        case .readThink: readThinkSection
        case .readKept: readKeptSection
        case .sound: Section { ForEach(SettingsPage.voice) { row($0) } }
        case .listening: listeningSection
        case .voices: voicesSection
        case .meeting: meetingSection
        case .ways:
            placesSection
            InboxSection(inbox: viewModel.phoneActions.inbox)
            Section { NavigationLink(value: SettingsPage.keys) { Text(tr("KakaoNavi key", "카카오내비 키")) } }
        case .glasses:
            cameraSection
            glassesSection
            Section { NavigationLink(value: SettingsPage.link) { Text(tr("Register the glasses", "안경 등록")) } }
        case .others: Section { ForEach(SettingsPage.apps) { row($0) } }
        case .names: NamesSection(viewModel: viewModel)
        case .claudeApp:
            talkSection
            if AppFeatures.offers(tool: "remember") || !viewModel.memory.items.isEmpty { memorySection }
            if !AppFeatures.essentialsOnly { modesSection }
        case .kakao: KakaoTalkSection(sender: viewModel.kakaoTalk)
        case .youTube: youTubeSection
        case .screen:
            appearanceSection
            powerSection
        case .advanced: Section { ForEach(SettingsPage.technical) { row($0) } }
        case .api: directSection
        case .keys:
            routeSection
            speechKeySection
        case .engines: EngineSection(viewModel: viewModel)
        case .link: rayBanSection
        case .pictures: pictureSection
        case .about: aboutSection
        }
    }

    /// Only when something needs a hand: one line above everything else
    private var alarm: (page: SettingsPage, line: String)? {
        if !viewModel.config.hasDirectKey, !viewModel.config.connectionMode.usesPC { return (.api, tr("Without a key no question is answered", "질문에 답하려면 키를 넣어야 해요")) }
        if DirectClaudeClient.keyWasRefused { return (.api, tr("The key is not accepted any more", "키가 더는 통하지 않아요. 새로 넣어 주세요")) }
        if costTracker.isOverBudget(viewModel.config.monthlyBudgetUSD) { return (.api, tr("This month's limit is reached", "이번 달 요금 한도에 닿았어요")) }
        if viewModel.engineStatus?.offersAgain == true { return (.engines, tr("The voice could not be fetched", "목소리를 다 받지 못했어요")) }
        if !rayBanManager.isRegistered, viewModel.activeFrameSource == .rayBan { return (.link, tr("The glasses are not connected yet", "안경이 아직 연결되지 않았어요")) }
        return nil
    }

    // MARK: - Conversations in the Claude app

    private var talkSection: some View {
        Section {
            if !AppFeatures.essentialsOnly {
                Toggle(tr("Talk in the Claude app", "대화는 클로드 앱에서"), isOn: $draft.talkInClaude)
            }
            if draft.talkInClaude {
                Button {
                    dismiss()
                    viewModel.retryTalkShortcut()
                } label: {
                    Label { Text(tr("Open it now", "지금 열어 보기")) } icon: { WaveLetter.claude.fill(.tint).frame(width: 22, height: 22) }
                }
            }
        } header: {
            HUDLabel(tr("Conversation", "대화"))
        } footer: {
            FoldedNote(tr("This app answers questions itself and opens the Claude app only when you call it (“call Claude”, the Claude button, or “Hey Siri” and the name of the shortcut). Weather, routes, calendar, playlists and saved places cost nothing; other questions use the Claude API. Weather data by Open-Meteo.com (CC BY 4.0). If the shortcut does not lead to Claude, the Claude app is opened with the question written into it. While the iPhone is locked no other app can be opened: this app then answers briefly itself, and Siri can be asked with “민자 질문”.",
                    "질문에는 이 앱이 직접 답하고, 클로드 앱은 부를 때만 열어요(“\(draft.callNames.claude) 불러 줘”나 “클로드 불러 줘”, 화면의 클로드 버튼, 또는 “시리야”와 단축어 이름). 날씨, 길 안내, 일정 듣기, 재생목록, 저장한 주소는 요금이 없고, 그 밖의 질문은 클로드 API 요금이 들어요. 날씨 자료: Open-Meteo.com (CC BY 4.0). 단축어가 클로드로 이어지지 않으면 질문을 글로 적어 클로드 앱을 열어요. 아이폰이 잠겨 있으면 다른 앱을 열 수 없어서 이 앱이 짧게 직접 답하고, 시리에게 “민자 질문”이라고 해도 돼요."))
        }
    }

    // MARK: - Connection

    private var connectionSection: some View {
        Section {
            HStack(spacing: 14) {
                let statusColor = viewModel.isConnected ? Color.hudOK : Color.hudBad
                Image(systemName: viewModel.isConnected ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(statusColor)
                    .hudGlow(statusColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isConnected ? tr("Connected", "연결됨") : tr("Not connected", "연결 안 됨"))
                        .font(.hudDisplay(15))
                        .foregroundStyle(Color.hudInk)
                    Text(connectionDetail)
                        .font(.caption).foregroundStyle(Color.hudMuted)
                }
            }
            .padding(.vertical, 4)

            Picker(tr("Connection type", "연결 방식"), selection: $draft.connectionMode) {
                ForEach(ConnectionMode.allCases) { Text($0.label).tag($0) }
            }

            if draft.connectionMode.usesPC {
                LabeledContent(tr("PC address", "PC 주소")) {
                    TextField("192.168.178.20", text: $draft.gatewayHost)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                LabeledContent(tr("Away (Tailscale)", "외부 (Tailscale)")) {
                    TextField(tr("100.x.y.z – optional", "100.x.y.z – 선택"), text: $draft.remoteHost)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                LabeledContent(tr("Port", "포트")) {
                    // Separate text state: the field used to jump straight back to 18790 when deleting
                    TextField("18790", text: $portText)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .onChange(of: portText) { _, text in
                            if let port = Int(text), (1024...65535).contains(port) { draft.gatewayPort = port }
                        }
                }
                LabeledContent(tr("Token", "토큰")) {
                    SecureField(tr("from the dashboard", "대시보드에서 확인"), text: $draft.channelToken)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Button {
                    testConnection()
                } label: {
                    HStack {
                        Label(tr("Test connection", "연결 테스트"), systemImage: "bolt.horizontal.circle")
                        Spacer()
                        if isTesting {
                            ProgressView()
                        } else if let testResult {
                            Text(testResult.text).font(.caption).foregroundStyle(testResult.ok ? Color.hudOK : Color.hudBad)
                        }
                    }
                }
            }
        } header: {
            HUDLabel(tr("Connection", "연결"))
        } footer: {
            FoldedNote(connectionFooter)
        }
    }

    private var connectionDetail: String {
        guard viewModel.isConnected else { return tr("Scan the QR code or enter the details", "QR 코드를 스캔하거나 직접 입력하세요") }
        return viewModel.viaTailscale ? tr("Away via Tailscale – runs on your Claude subscription", "외부에서 Tailscale로 연결 – Claude 구독으로 동작") : tr("PC reachable, token valid", "PC 연결 가능, 토큰 유효")
    }

    private var connectionFooter: String {
        switch draft.connectionMode {
        case .channel:
            return tr("Easiest way: double-click start.cmd on the PC and scan the QR code in the dashboard with the iPhone camera. Free with your Claude subscription, all PC tools available. Away from home: install Tailscale (free) on the PC and iPhone and pair again – then the app reaches your PC at home over mobile data too, still on your subscription.", "가장 쉬운 방법: PC에서 start.cmd를 실행하고 대시보드의 QR 코드를 아이폰 카메라로 스캔하세요. Claude 구독으로 무료이고 PC 도구를 모두 쓸 수 있어요. 외부에서는 PC와 아이폰에 Tailscale(무료)을 설치하고 다시 연결하면 모바일 데이터로도 집 PC에 닿아요.")
        case .gateway:
            return tr("Gateway mode: standalone server on the PC with an Anthropic API key (pay per request). The token is shown in the server window at startup.", "게이트웨이 방식: PC에서 Anthropic API 키로 동작하는 독립 서버예요(사용량만큼 과금). 토큰은 서버를 시작할 때 창에 표시돼요.")
        case .direct:
            return tr("No PC: the iPhone asks Claude directly over the internet (mobile data works too). Needs an API key, see below.", "PC 없이: 아이폰이 인터넷으로 Claude에게 직접 물어봐요(모바일 데이터도 가능). API 키가 필요해요(아래 참고).")
        }
    }

    // MARK: - No PC

    private var directSection: some View {
        Section {
            LabeledContent(tr("API key", "API 키")) {
                SecureField("sk-ant-…", text: $draft.anthropicAPIKey)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            if !draft.anthropicAPIKey.isEmpty && !draft.hasDirectKey {
                Label(tr("This does not look like an Anthropic API key (starts with sk-ant-)", "Anthropic API 키 형식이 아니에요 (sk-ant-로 시작해요)"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Color.hudWarn)
            }
            Picker(tr("Model", "모델"), selection: $draft.directModel) {
                ForEach(DirectClaudeClient.models) { model in
                    VStack(alignment: .leading) {
                        Text(model.name)
                        Text(model.hint).font(.caption).foregroundStyle(.secondary)
                    }
                    .tag(model.id)
                }
            }
            if draft.connectionMode.usesPC {
                Toggle(tr("Automatic when the PC is unreachable", "PC에 연결되지 않으면 자동 전환"), isOn: $draft.directFallback)
            }
            Toggle(tr("Web search (weather, opening hours …)", "웹 검색 (날씨, 영업시간 등)"), isOn: $draft.webSearchEnabled)
            costGuardRows
            Button(viewModel.isConnected ? tr("Reconnect", "다시 연결") : tr("Connect", "연결")) {
                // A key just typed in counts for it, too
                if hasChanges { saveChanges() } else { Task { await viewModel.connect() } }
            }
            if let url = URL(string: "https://console.anthropic.com/settings/keys") {
                Link(destination: url) { Label(tr("Create an API key at Anthropic", "Anthropic에서 API 키 만들기"), systemImage: "key") }
            }
        } header: {
            HUDLabel("Claude API")
        } footer: {
            FoldedNote("질문마다 API 요금이 들어요. Opus 5.5는 보통 1–3센트, Fable 5.2는 그 2배쯤, Sonnet은 절반, Haiku는 일부 수준이에요. 웹 검색은 1회에 약 1센트예요. API 키는 이 iPhone의 키체인에만 저장돼요. 요금은 10달러부터 5달러마다 알려 드려요. 한도는 매달 50달러에서 시작하고, 한도에 닿으면 계속 쓸지 물어본 뒤 “네”라고 하면 10달러씩 올려요. 80달러를 넘겨서는 쓸 수 없어요.")
        }
    }

    // MARK: - Light and dark

    private var appearanceSection: some View {
        Section {
            Picker(tr("Appearance", "화면 모드"), selection: $draft.appearanceMode) {
                ForEach(AppearanceMode.allCases) { Text($0.label).tag($0) }
            }
            if draft.appearanceMode == .schedule {
                DatePicker(tr("Light from", "밝은 화면 시작"), selection: minuteOfDay(\.lightFromMinutes), displayedComponents: .hourAndMinute)
                DatePicker(tr("Dark from", "어두운 화면 시작"), selection: minuteOfDay(\.darkFromMinutes), displayedComponents: .hourAndMinute)
            }
        } header: {
            HUDLabel(tr("Appearance", "화면"))
        } footer: {
            FoldedNote(tr("\"Same as iPhone\" follows the iPhone's light or dark mode, including its own schedule. \"By time of day\" switches at the two times set here, whatever the iPhone shows.", "“아이폰 설정 따르기”는 아이폰의 라이트·다크 모드(자동 전환 포함)를 그대로 따라요. “시간에 따라 전환”은 아이폰 설정과 상관없이 여기서 정한 두 시각에 바뀌어요."))
        }
    }

    /// A minute of the day (0 ..< 1440) from the settings as the time of a date picker
    private func minuteOfDay(_ keyPath: WritableKeyPath<ClaudeConfig, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minutes = draft[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                draft[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    // MARK: - Meeting briefing

    private var meetingSection: some View {
        let korean = viewModel.usesKorean
        return Section {
            if AppFeatures.meetingListening {
                Button {
                    if viewModel.meetingActive { viewModel.stopMeeting() } else { viewModel.notice = viewModel.startMeeting() }
                } label: {
                    Label(viewModel.meetingActive ? (viewModel.interpretingOnly ? tr("End live translation", "실시간 번역 끝내기") : korean ? "회의듣기 끝내기" : "End meeting briefing")
                                                  : (korean ? "회의듣기 시작" : "Start meeting briefing"),
                          systemImage: viewModel.meetingActive ? "stop.circle" : "waveform.badge.mic")
                }
            }
            if AppFeatures.meetingListening, korean, draft.naturalVoice {
                Toggle("통역도 새 목소리로 (조금 늦게 나와요)", isOn: $draft.naturalVoiceInterprets)
            }
            // Records written earlier stay readable
            if AppFeatures.meetingListening || !viewModel.meetingStore.records.isEmpty {
                NavigationLink {
                    MeetingsView(store: viewModel.meetingStore, korean: korean, makeSummary: viewModel.makeSummary)
                } label: {
                    Label(korean ? "회의 기록" : "Meeting records", systemImage: "doc.text")
                }
            }
            // Notes written earlier stay readable, too
            if AppFeatures.offers(tool: "notebook") || !viewModel.notebook.entries.isEmpty {
                NavigationLink {
                    NotebookView(store: viewModel.notebook, korean: korean)
                } label: {
                    Label(korean ? "노트 (일기·관심사·학습·단어장·현장 점검)" : "Notebooks (diary, interests, study, words, inspection)",
                          systemImage: "book.closed")
                }
            }
        } header: {
            HUDLabel(!AppFeatures.meetingListening ? (korean ? "노트" : "Notebooks") : AppFeatures.essentialsOnly ? (korean ? "회의듣기" : "Meeting briefing") : korean ? "회의듣기 · 노트" : "Meeting briefing · Notebooks")
        } footer: {
            if AppFeatures.meetingListening { Text(korean
                ? "회의 중 어려운 용어를 한 문장으로 설명하고, 법 조항·수치·기준값 같은 말이 맞는지 바로 확인해 “맞아요 / 틀려요 / 확인이 필요해요”로 알려 줘요. 의견에는 끼어들지 않아요. 회의 중에는 아이폰 마이크로 들으니 아이폰을 탁자 위에 두세요. 설명은 안경으로만 들려요(안경이 없으면 화면에만 표시). 음성은 저장하지 않고 받아쓴 글만 이 아이폰에 남겨요. 90분이 지나면 자동으로 끝나요."
                : "Explains difficult terms in one sentence and checks stated facts at once (correct / wrong / needs checking); opinions are left alone. The iPhone microphone listens during a meeting, so put the iPhone on the table; notes are spoken on the glasses only (shown on screen without them). No audio is stored, only the transcript on this iPhone. Ends by itself after 90 minutes.") }
        }
    }

    // MARK: - Reading aide

    private var explains: Bool { draft.readingMode != .aloud || draft.readingNotes != .none }

    /// The voice that reads the book
    @ViewBuilder
    private var readAloudSection: some View {
        Section {
            choice(tr("Way of reading", "읽는 방식"), $draft.readingStyle, ReadingStyle.allCases) { tr($0.english, $0.korean) }
            if draft.readingMode == .aloud {
                choice(tr("Reading speed", "읽는 속도"), $draft.readingSpeed, ReadingSpeed.allCases) { tr($0.english, $0.korean) }
            }
            choice(tr("Pause between sentences", "문장 사이 쉬기"), $draft.readingGap, ReadingGap.allCases) { tr($0.english, $0.korean) }
            // Without the microphone "직접 읽기" and explanations on request would be nothing
            if draft.readingMode != .own, !(draft.readingMode == .explain && draft.readingDelay == ReadingPlanner.onRequest) { Toggle(tr("Hear me while reading", "읽는 중에 내 말 듣기"), isOn: $draft.readingHears) }
            if draft.readingHears || draft.readingMode != .explain || draft.readingDelay == ReadingPlanner.onRequest {
                NavigationLink {
                    HearingLimitPage(seconds: $draft.readingHearsFor)
                } label: {
                    LabeledContent(tr("Microphone off after", "말씀이 없으면 마이크 끄기"), value: tr(HearingLimit.english(draft.readingHearsFor), HearingLimit.korean(draft.readingHearsFor)))
                }
            }
            NavigationLink(value: SettingsPage.voices) { Text(tr("Voices", "목소리 고르기")) }
        } footer: {
            FoldedNote(tr("“Read myself”: you read with your own eyes, the app photographs the open pages once and keeps quiet. Say a word or the beginning of a sentence and “what does it mean?”, and you get one short answer. Say “turned” after turning the page. “Explanations only”: you read, the glasses take pictures of the book every few minutes, and difficult words and sentences are explained. “Read all”: a few seconds after the start a picture is taken and the left page is read to you, with explanations in between, after the page or without. After every page you are asked: say “yes” to go on, “no” to end, “wait” or “read it again”. Meanwhile the iPhone's own microphone is on, also behind a locked screen; the glasses' microphone stays free for Meta. By voice: “start reading”, “read to me”, “stop reading”. The reading speed counts for the book and its explanations only. The pictures go to the Claude API; estimated cost an hour: explaining every 5 minutes about 0.4 dollars, reading aloud without a break about 0.5 to 0.8, with “Read carefully” off about a twentieth. Letters that are too small or blurred are left out, not guessed. Sound takes about 30 MB an hour.",
                    "‘직접 읽기’는 눈으로 직접 읽는 방식이에요. 앱은 펼친 쪽을 한 번 찍어 기억하고 조용히 있어요. 막힌 말이나 문장 앞부분을 읽고 “무슨 뜻이야?”, “문장이 어색해”라고 하면 한두 문장으로 답해요. 쪽을 넘기면 “넘겼어”라고 해 주세요. 카메라를 아이폰으로 고르면 돋보기를 쓰고 읽다가 막힌 쪽만 찍으면 돼요. 끝낼 때는 막혔던 곳을 알려 드려요. ‘설명만’은 직접 읽으시는 동안 정한 간격으로 책을 찍어 어려운 단어와 문장을 설명해요. 카메라를 아이폰으로 고르면 촬영 버튼으로 직접 찍고, 소리는 연결한 이어폰으로 들려요. 찍고 나서 몇 분 뒤에 설명할지도 20분까지 정할 수 있고, 그동안에는 조용히 있어요. “3분 뒤에 설명해 줘”라고 말해도 돼요. ‘내가 원할 때’로 두면 아이폰 마이크로 듣고 있다가 “설명해 줘”라고 할 때만 펼친 쪽을 찍어 설명해요. ‘전체 읽기’는 시작하고 정한 시간 뒤에 찍어 왼쪽부터 모두 읽어 줘요. 어려운 말은 읽는 중간에 바로 설명하거나, 한 쪽을 다 읽고 “167쪽 아래에서 세 번째 줄”처럼 가까운 쪽에서 센 줄을 말하며 모아서 설명하거나, 설명하지 않게 고를 수 있어요. 한 쪽을 읽을 때마다 물어보니 “네”라고 하면 이어 가고, “아니”라고 하면 끝나요. “잠깐만”, “다시 읽어 줘”도 돼요. 읽어 주는 동안에는 화면이 잠겨도 아이폰 마이크가 켜져 있고, 안경 마이크는 메타가 쓸 수 있게 비워 둬요. 말로는 “독서시작”, “책 읽어 줘”, “독서종료”, “설명 수준 고1로 바꿔 줘”, “조금 천천히 읽어 줘”, “설명은 한 쪽 다 읽고 해 줘”라고 하면 돼요. 사진은 클로드 API로 보내요. 1시간 추정 요금은 ‘설명만’이 5분 간격일 때 약 0.4달러, 전체 읽기를 쉬지 않고 쓰면 약 0.5~0.8달러예요. ‘정확한 모델로 읽기’를 끄면 약 20분의 1이에요. 너무 작거나 흐린 글자는 추측하지 않고 빼요. 줄은 본문과 문단 사이 제목만 세고, 쪽 번호와 각주, 여백에 있는 제목은 세지 않아요. 인식률은 읽지 못한 곳이 얼마나 되는지로 어림한 값이에요. 잘못 읽은 글자는 앱이 알 수 없어서 들어 있지 않아요. 소리 파일은 1시간에 약 30MB예요."))
        }
        Section {
            Toggle(tr("Earphone buttons and lock screen", "이어폰 버튼과 잠금 화면으로 조작"), isOn: $draft.readingButtons)
        } footer: {
            FoldedNote(tr("Play and stop, previous and next sentence with the buttons of your earphones or glasses and on the lock screen. iOS allows that only while no other app plays at the same time, so a sound of another app may stop the reading for a moment; it goes on by itself. Not tried with your glasses yet. If the reading stops too often, switch it off.",
                    "이어폰이나 안경의 버튼, 잠금 화면에서 재생과 멈춤, 앞뒤 문장으로 옮길 수 있어요. 아이폰은 다른 앱과 소리를 섞지 않을 때만 이 버튼을 내줘요. 그래서 켜 두면 다른 앱 소리에 읽기가 잠깐 멈출 수 있고, 그 뒤에는 저절로 이어져요. 안경에서는 아직 확인하지 못했으니, 읽기가 자주 끊기면 꺼 주세요."))
        }
    }

    /// Everything about the explanations, and nothing else
    @ViewBuilder
    private var readExplainSection: some View {
        if explains {
            Section {
                choice(tr("Explain for", "설명 수준"), $draft.readingLevel, ReadingLevel.allCases) { tr($0.english, $0.korean) }
                if draft.readingMode == .explain {
                    choice(tr("When to explain", "언제 설명할지"), $draft.readingDelay, ReadingPlanner.offeredDelays) {
                        $0 == ReadingPlanner.onRequest ? tr("when I ask", "내가 원할 때") : $0 == 0 ? tr("at once", "찍고 바로") : tr("\($0) min", "찍고 \($0)분 뒤")
                    }
                }
                choice(tr("Speed of the explanations", "설명하는 속도"), $draft.readingNoteRate, ReadingSpeed.allCases) { tr($0.english, $0.korean) }
                if draft.readingStyle != .aloudBetween {
                    choice(tr("Pause after naming the place", "위치를 말한 뒤 쉬기"), $draft.readingPlaceRest, ReadingPlaceRest.allCases) { tr($0.english, $0.korean) }
                }
            }
            if draft.readingMode != .own {
                Section(hud: tr("What is explained", "무엇을 설명할지")) {
                    ForEach(ReadingField.allCases) { field in
                        Toggle(field == .reference ? tr("Pronouns (who “he” is)", "대명사 (‘그’가 누구인지)") : tr(field.english, field.korean), isOn: Binding(
                            get: { draft.readingFields.contains(field) },
                            set: { on in if on { draft.readingFields.insert(field) } else { draft.readingFields.remove(field) } }))
                    }
                    Toggle(tr("What the author says, at the end of a page", "쪽 끝에 저자의 말 정리"), isOn: $draft.readingGist)
                }
            }
        } else { noExplanations }
    }

    private var noExplanations: some View {
        Section {
            Text(tr("The way of reading is without explanations. With another one they can be set here.", "지금 읽는 방식은 ‘전체 읽기만’이라 설명하지 않아요. 아래에서 방식을 바꾸면 여기에서 정할 수 있어요."))
            choice(tr("Way of reading", "읽는 방식"), $draft.readingStyle, ReadingStyle.allCases) { tr($0.english, $0.korean) }
        }
    }

    @ViewBuilder
    private var readThinkSection: some View {
        Group {
            Section {
                choice(tr("Help me grow", "읽는 힘 키우기"), $draft.readingGrowth, ReadingGrowth.allCases) { tr($0.english, $0.korean) }
                if explains {
                    choice(tr("Ask me before explaining", "설명 전에 내 생각 묻기"), Binding(get: { draft.readingAsks }, set: { draft.readingGuess = $0 }),
                           draft.readingGrowth == .deep ? [.once, .twice] : ReadingGuess.allCases) { tr($0.english, $0.korean) }
                    Toggle(tr("Let me mend broken sentences first", "비문은 내가 먼저 고쳐 보기"), isOn: $draft.readingMends)
                }
            } footer: {
                FoldedNote(tr("Help me grow, light: one thing of an earlier reading at the start (after 1, 3, 7 and 30 days), and at the end you close the book and say what has stayed. Deep: also one question a page before the explanation; when you have the meaning by yourself it asks why the author says so, and then what an opponent would say. Say nothing, “I don't know” or “stop” whenever you like. Every answer of yours costs about 0.5 to 1 cent, at the end of a long reading up to about 3 cents (estimate). Mend first: a broken sentence is read as printed, and you say how you would put it; at most twice a page. By voice, without a switch: “copy a sentence” and “I want to ask the author”.",
                              "‘읽는 힘 키우기’를 ‘가볍게’로 두면 독서를 시작할 때 전에 읽은 것 하나를 1일, 3일, 7일, 30일 뒤에 다시 묻고, 마칠 때 책을 덮고 남은 것을 말해 보게 해요. ‘깊게’는 여기에 더해 쪽마다 한 번, 설명하기 전에 먼저 생각을 물어요. 뜻을 스스로 잘 푸시면 저자가 왜 그렇게 말했는지, 반대하는 사람은 뭐라고 할지로 물음이 깊어져요. 대답하기 싫으면 가만히 계시거나 “몰라”, “끝”이라고 하시면 돼요. “끝날 때 묻지 마”라고 하면 꺼져요. 대답 한 번에 0.5~1센트, 오래 읽은 날의 마지막 물음은 3센트까지 들 것으로 추정해요. ‘비문은 내가 먼저 고쳐 보기’는 비문을 책에 적힌 그대로 읽고 어떻게 고치면 좋을지 물어봐요. 한 쪽에 두 번까지예요. 스위치 없이 말로 부르는 것도 있어요. “필사하자”라고 하거나 필사 버튼을 누르면 고르신 문장을 천천히 불러 드리고 쪽수와 함께 모아 두어요. 직접 고르면 요금이 없고, 민자에게 “골라 줘”라고 하면 약 1센트가 들어요. “저자에게 물어볼래”라고 하면 저자의 입장에서 상상한 답을 들려 드려요."))
            }
            Section(hud: tr("What you did by yourself", "내가 스스로 해낸 것")) {
                Text(GrowthLog.stored.told()).font(.subheadline).lineSpacing(4).foregroundStyle(Color.hudInk)
                Text(tr("By voice: “how much have I improved?” Kept on this iPhone only.", "말로는 “나 얼마나 늘었어?”라고 물어보세요. 이 기록은 아이폰에만 남아요.")).font(.footnote).foregroundStyle(Color.hudMuted)
            }
        }
    }

    @ViewBuilder
    private var readPhotosSection: some View {
        Section {
            Picker(tr("Camera", "카메라"), selection: $draftSource) {
                ForEach(FrameSourceType.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            // When asked for, and with the iPhone as the camera, no picture is taken by itself
            if draft.readingMode == .explain, draft.readingDelay != ReadingPlanner.onRequest, draftSource != .iPhone {
                choice(tr("Take pictures every", "사진 찍는 간격"), $draft.readingMinutes, ReadingPlanner.minuteChoices) { tr("\($0) min", "\($0)분") }
            }
            if draft.readingMode == .aloud, draftSource != .iPhone {
                choice(tr("Picture after", "촬영까지 기다리는 시간"), $draft.readingWait, ReadingPlanner.waitChoices(with: draft.readingWait)) { tr("\($0) s", "\($0)초") }
            }
            // Reading aloud takes one sharp picture: every further one would mean 15 seconds of waiting
            if draft.readingMode == .explain, draftSource != .iPhone {
                choice(tr("Pictures each time", "한 번에 찍는 장수"), $draft.readingPhotos, ReadingPlanner.photoChoices) { tr("\($0)", "\($0)장") }
            }
            Toggle(tr("Read carefully (costs more)", "더 정확하게 읽기 (요금이 더 들어요)"), isOn: $draft.readingCareful)
        }
        readingPictureSettings
    }

    private var readKeptSection: some View {
        Section {
            Toggle(tr("Keep sound and notes", "소리와 노트 저장"), isOn: $draft.readingKeeps)
            NavigationLink(tr("Listen again and notes", "다시 듣기와 노트")) { ReadingRecordsView(viewModel: viewModel) }
        }
    }

    /// The name above, what is chosen below it: nothing is cut off in large letters. The choices get a page of their own
    private func choice<Value: Hashable>(_ title: String, _ selection: Binding<Value>, _ values: [Value], sample: ((Value) -> Void)? = nil, name: @escaping (Value) -> String) -> some View {
        NavigationLink {
            ChoiceList(title: title, selection: selection, values: values, name: name, sample: sample)
        } label: {
            let value = name(selection.wrappedValue)
            // The value on the right when both fit, otherwise below: nothing is cut off in large letters
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title).foregroundStyle(Color.hudInk)
                    Spacer(minLength: 12)
                    Text(value).foregroundStyle(Color.hudMuted)
                }
                .lineLimit(1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.hudInk)
                    Text(value).foregroundStyle(Color.hudMuted)
                }
            }
            .padding(.vertical, 3)
        }
    }

    /// Everything about the pictures that may have to be tried out with the glasses
    @ViewBuilder
    private var readingPictureSettings: some View {
            Section {
                Picker(tr("Pictures", "사진 방식"), selection: $draft.readingPictures) {
                    ForEach(ReadingPictures.allCases) { Text(tr($0.english, $0.korean)).tag($0) }
                }
                Picker(tr("Wait for the sharp picture", "선명한 사진 기다리기"), selection: $draft.readingTransfer) {
                    ForEach(ReadingPlanner.transferChoices, id: \.self) { Text(tr("\($0) s", "\($0)초까지")).tag($0) }
                }
                Toggle(tr("Compress the sharp picture more", "선명한 사진 더 압축하기"), isOn: $draft.readingCompresses)
                Picker(tr("Small pictures", "작은 사진 장수"), selection: $draft.readingSmallPhotos) {
                    ForEach(ReadingPlanner.smallPhotoChoices, id: \.self) { Text(tr("\($0)", "\($0)장")).tag($0) }
                }
                if viewModel.readingCameraHasGivenUp {
                    Button(tr("Try sharp pictures again", "선명한 사진 다시 시도하기")) { viewModel.forgetReadingCamera() }
                }
            } footer: {
                FoldedNote(tr("The sharp picture (3024×4032) shows small print far better but takes longer to arrive. Automatic: if it is not here in time, the small pictures are taken instead; after two such readings they are taken at once.",
                        "선명한 사진(3024×4032)은 작은 글자가 훨씬 잘 보이지만 넘어오는 데 시간이 걸려요. ‘자동’은 정한 시간 안에 안 오면 작은 사진 여러 장을 찍어 함께 읽고, 두 번의 독서에서 이어서 안 오면 다음부터 바로 작은 사진을 찍어요."))
            }
            Section {
                Toggle(tr("Take shadows off", "그림자 없애고 읽기"), isOn: $draft.readingEvensLight)
            } footer: {
                FoldedNote(tr("Pictures of the book are not kept. The last one stays in memory until the reading ends.",
                        "찍은 책 사진은 아이폰에도 구글 드라이브에도 저장하지 않아요. 독서를 하는 동안에만 잠깐 가지고 있다가, 독서가 끝나면 지워요."))
            }
    }

    // MARK: - Cost guard

    @ViewBuilder
    private var costGuardRows: some View {
        let korean = viewModel.usesKorean
        LabeledContent(korean ? "오늘 사용" : "Today", value: CostTracker.usd(costTracker.dayUSD))
        LabeledContent(korean ? "이번 달 사용" : "This month",
                       value: "\(CostTracker.usd(costTracker.monthUSD)) · \(costTracker.monthAnswers)\(korean ? "회" : " answers")")
        LabeledContent(korean ? "이번 달 한도" : "This month's limit",
                       value: "\(CostTracker.usd(viewModel.config.monthlyBudgetUSD)) · " + (korean ? "최대 " : "max ") + CostTracker.usd(CostTracker.hardLimitUSD))
    }

    // MARK: - Memory

    private var youTubeSection: some View {
        Section {
            NavigationLink {
                YouTubePlaylistsView(playlists: playlists)
            } label: {
                LabeledContent {
                    Text(tr("\(playlists.items.count) playlists", "\(playlists.items.count)개"))
                } label: {
                    Label(tr("YouTube playlists", "유튜브 재생목록"), systemImage: "play.rectangle")
                }
            }
        } header: {
            HUDLabel(tr("YouTube", "유튜브"))
        } footer: {
            FoldedNote(tr("Register a playlist once, then say \"play favourite instrumentals\".", "재생목록을 한 번 등록해 두면 “좋아하는 연주곡 틀어 줘”라고 말해서 재생해요."))
        }
    }

    // MARK: - KakaoNavi

    private var routeSection: some View {
        let key = draft.kakaoNativeKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        return Section {
            LabeledContent(tr("Kakao native app key", "카카오 네이티브 앱 키")) {
                SecureField(tr("optional", "선택"), text: $draft.kakaoNativeKey)
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            if !key.isEmpty, !CalendarPlanner.isKakaoKey(key) {
                Label(tr("This does not look like a native app key (32 characters, 0-9 and a-f)", "네이티브 앱 키 형식이 아니에요 (숫자와 a~f로 된 32자)"), systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(Color.hudWarn)
            }
            // Sideloadly changes the bundle ID when it signs the app – Kakao needs the one that is really installed
            Button {
                UIPasteboard.general.string = bundleId
                viewModel.notice = tr("Bundle ID copied", "번들 ID를 복사했어요")
            } label: {
                LabeledContent {
                    Text(bundleId).font(.caption).textSelection(.enabled)
                } label: {
                    Label(tr("Copy bundle ID", "번들 ID 복사"), systemImage: "doc.on.doc")
                }
            }
            if let url = URL(string: "https://developers.kakao.com/console/app") {
                Link(destination: url) { Label(tr("Kakao Developers", "카카오 개발자 사이트 열기"), systemImage: "key") }
            }
        } header: {
            HUDLabel(tr("Directions", "길 안내"))
        } footer: {
            FoldedNote(tr("Without a key routes open in KakaoMap. With the key car routes open in KakaoNavi; say “with KakaoMap” for the other one. Enter the bundle ID above for the native app key at Kakao Developers.", "키가 없으면 길 안내는 카카오맵으로 열려요. 키를 넣으면 자동차 길 안내가 카카오내비로 열리고, “카카오맵으로”라고 말하면 카카오맵으로 열려요. 카카오 개발자 사이트의 [플랫폼 키] → [네이티브 앱 키]에 위 번들 ID를 등록해 주세요."))
        }
    }

    private var placesSection: some View {
        Section {
            NavigationLink {
                PlacesView(store: viewModel.places)
            } label: {
                Label(tr("Home and work address", "집·회사 주소"), systemImage: "house")
            }
        } header: {
            HUDLabel(tr("Home and work", "집·회사"))
        } footer: {
            FoldedNote(tr("Say “take me home” or “to work” and the route opens.", "“집으로 가자”, “회사로 안내해 줘”라고 말하면 이 주소로 길 안내가 열려요."))
        }
    }

    private var memorySection: some View {
        Section {
            NavigationLink {
                MemoryView(memory: viewModel.memory, enabled: $draft.memoryEnabled)
            } label: {
                LabeledContent {
                    Text(draft.memoryEnabled ? tr("\(viewModel.memory.items.count) entries", "\(viewModel.memory.items.count)개") : tr("off", "꺼짐"))
                } label: {
                    Label(tr("What Claude knows about you", "Claude가 나에 대해 아는 것"), systemImage: "brain.head.profile")
                }
            }
        } header: {
            HUDLabel(tr("Memory", "기억"))
        } footer: {
            FoldedNote(tr("\"Hey Claude, remember …\" – Claude keeps it, with or without the PC. Knowledge from your Claude chats comes in by pasting or directly through the Claude desktop app on the PC (\"Transfer what you know about me to the glasses\").", "“AI 클로드, … 기억해 줘”라고 말하면 Claude가 기억해요. Claude 앱에서 나눈 대화 내용은 붙여 넣어서 가져올 수 있어요."))
        }
    }

    // MARK: - Modes

    private var modesSection: some View {
        Section {
            ForEach(VisionMode.builtInModes) { mode in
                Toggle(isOn: Binding(
                    get: { modeManager.isBuiltInModeVisible(mode.id) },
                    set: { _ in modeManager.toggleBuiltInModeVisibility(id: mode.id) }
                )) {
                    Label { Text(mode.title(korean: viewModel.usesKorean)) } icon: { Image(systemName: mode.icon).foregroundStyle(mode.swiftColor) }
                }
                .disabled(mode.id == VisionMode.general.id)
            }
            ForEach(modeManager.customModes) { mode in
                Label { Text(mode.title(korean: viewModel.usesKorean)) } icon: { Image(systemName: mode.icon).foregroundStyle(mode.swiftColor) }
            }
            .onDelete { indexSet in
                let modes = modeManager.customModes
                indexSet.map { modes[$0].id }.forEach { modeManager.deleteCustomMode(id: $0) }
            }
            Button {
                showAddCustomMode = true
            } label: {
                Label(tr("Create custom mode", "새 모드 만들기"), systemImage: "plus.circle.fill")
            }
        } header: {
            HUDLabel(tr("Expert modes", "전문 모드"))
        } footer: {
            FoldedNote(tr("Modes give Claude expertise and an answer style. Active mode: \(modeManager.activeMode.title(korean: viewModel.usesKorean)). Swipe left to delete custom modes.", "모드는 Claude에게 전문 분야와 답변 방식을 정해 줘요. 현재 모드: \(modeManager.activeMode.title(korean: viewModel.usesKorean)). 직접 만든 모드는 왼쪽으로 밀어 삭제해요."))
        }
    }

    // MARK: - Camera

    private var cameraSection: some View {
        Section {
            Picker(tr("Camera", "카메라"), selection: $draftSource) {
                ForEach(FrameSourceType.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            .pickerStyle(.segmented)

        } header: {
            HUDLabel(tr("Camera", "사진 찍는 카메라"))
        }
    }

    private var pictureSection: some View {
        Section {
            LabeledContent(tr("Status", "상태"), value: viewModel.frameSourceStatus.label)

            VStack(alignment: .leading) {
                LabeledContent(tr("Send image to Claude every", "Claude에 영상을 보내는 간격"), value: String(format: "%.1f s", draft.videoFrameInterval))
                Slider(value: $draft.videoFrameInterval, in: 0.5...5.0, step: 0.5)
            }
            VStack(alignment: .leading) {
                LabeledContent(tr("JPEG quality", "JPEG 화질"), value: "\(Int(draft.videoJPEGQuality * 100)) %")
                Slider(value: $draft.videoJPEGQuality, in: 0.3...1.0, step: 0.05)
            }
        } header: {
            HUDLabel(tr("Pictures for questions", "질문할 때 보내는 사진"))
        } footer: {
            FoldedNote(tr("With every question the current image goes to Claude. Higher quality helps with reading text but uses more data.", "질문할 때마다 현재 영상이 Claude에 전달돼요. 화질이 높으면 글자를 읽기 좋지만 데이터를 더 써요."))
        }
    }

    // MARK: - Glasses

    private var glassesSection: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "eyeglasses").font(.system(size: 22)).foregroundStyle(accent).hudGlow(accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rayBanManager.deviceModel ?? rayBanManager.glassesName).font(.body)
                    if rayBanManager.deviceModel != nil {
                        Text(rayBanManager.glassesName).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let battery = rayBanManager.batteryLevel {
                    Label("\(battery) %", systemImage: batteryIcon(battery)).font(.caption)
                }
            }
            LabeledContent(tr("You hear me on", "지금 소리 나는 곳"), value: AudioSessionManager.shared.currentRouteLabel)
            Button {
                showRayBanInstructions = true
            } label: {
                Label(tr("Ray-Ban Meta Gen 2 guide", "안경 사용 안내"), systemImage: "book.closed.fill")
            }
        } header: {
            HUDLabel(tr("Ray-Ban Meta", "안경"))
        }
    }

    private var rayBanSection: some View {
        Section {
            LabeledContent(tr("Registration", "등록"), value: rayBanManager.registrationLabel)
            if let open = rayBanManager.hingesOpen {
                LabeledContent(tr("Temples", "안경다리"), value: open ? tr("open", "펼침") : tr("closed", "접힘"))
            }
            if let hint = rayBanManager.updateHint {
                Label(hint, systemImage: "arrow.down.circle").font(.caption).foregroundStyle(Color.hudWarn)
            }
            if rayBanManager.isRegistered {
                Button(tr("Unregister glasses", "안경 등록 해제"), role: .destructive) {
                    Task { await rayBanManager.unregister() }
                }
            } else {
                Button {
                    Task { await viewModel.connectGlasses() }
                } label: {
                    Label(tr("Connect glasses via Meta AI", "Meta AI로 안경 연결"), systemImage: "link.circle.fill")
                }
            }
            Toggle(isOn: $draft.metaLaunch) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Call through Meta (test)", "메타로 부르기 (시험)"))
                    Text(tr("“Hey Meta, open the Minja app”. Works best with Meta AI set to English.", "“Hey Meta, open the Minja app”이라고 말해요. 메타 AI 언어가 영어일 때 될 가능성이 커요."))
                        .font(.caption).foregroundStyle(Color.hudMuted)
                }
            }
        } header: {
            HUDLabel(tr("Ray-Ban Meta", "Meta 안경"))
        } footer: {
            FoldedNote(tr("Register once: the Meta AI app opens for confirmation. After that the glasses always take priority – camera, microphone and speakers of the Ray-Ban Meta first, the iPhone only as a fallback. The glasses' camera only turns on for a photo when you ask something that needs an image. With a car connected, the car comes first until you say “listen on the glasses”. For a speaker or earphones say “listen on Bluetooth”. A choice ends after an hour without use.", "한 번만 등록하면 돼요. 등록할 때 Meta AI 앱이 열려 확인을 받아요. 그 뒤로는 안경의 카메라·마이크·스피커를 먼저 쓰고, 아이폰은 보조로만 써요. 안경 카메라는 영상이 필요한 질문을 할 때만 켜져요. 차에 연결되면 처음에는 차로 들려요. “안경으로 듣기”라고 하면 안경으로, “블루투스로 듣기”라고 하면 스피커 같은 다른 블루투스 기기로 바뀌어요. 고른 곳은 1시간 동안 쓰지 않으면 풀려요."))
        }
    }

    private func batteryIcon(_ level: Int) -> String {
        switch level {
        case ..<15: return "battery.0percent"
        case ..<40: return "battery.25percent"
        case ..<65: return "battery.50percent"
        case ..<90: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    // MARK: - Language

    /// System-voice picker: lists the voices installed for the chosen language (Premium first) + a preview button
    @ViewBuilder
    private var voicePickerRow: some View {
        let korean = viewModel.usesKorean
        let voices = SpeechManager.installedVoices(for: draft.speechLanguage)
        Picker(korean ? "목소리" : tr("Voice", "목소리"), selection: $draft.systemVoiceId) {
            Text(korean ? "자동 (가장 좋은 음성)" : "Automatic (best voice)").tag("")
            ForEach(voices, id: \.identifier) { voice in
                Text("\(voice.name) · \(Self.qualityLabel(voice.quality, korean: korean))").tag(voice.identifier)
            }
        }
        Button {
            viewModel.speechManager.previewVoice(
                id: draft.systemVoiceId,
                text: korean ? "안녕하세요. 이 목소리로 말할게요." : "Hello, this is how I sound.")
        } label: {
            Label(korean ? "선택한 목소리 들어보기" : "Preview this voice", systemImage: "play.circle")
        }
        if voices.allSatisfy({ $0.quality != .premium }) {
            Text(korean
                 ? "프리미엄 음성이 안 보이면: 설정 → 손쉬운 사용 → 음성 콘텐츠 → 음성 → 한국어에서 「유나(프리미엄)」을 받으세요. 받은 뒤 이 앱을 껐다 켜면 목록에 나와요."
                 : "No premium voice yet? Install one in iOS Settings → Accessibility → Spoken Content → Voices, then reopen this app.")
                .font(.caption).foregroundStyle(Color.hudMuted)
        }
    }

    @ViewBuilder
    private var naturalVoiceRows: some View {
        Toggle("자연스러운 새 목소리로 말하기", isOn: $draft.naturalVoice)
        Text(naturalVoiceStatus).font(.caption).foregroundStyle(Color.hudMuted)
    }

    /// Who says what (user, 2027-01-01: "두가지 … 중에 어떤 역할을 맡길지 선택할 수 있게"); both can be heard where they are chosen
    private func voiceRole(_ title: String, _ selection: Binding<ReadingVoice>) -> some View {
        choice(title, selection, ReadingVoice.allCases, sample: { voice in
            if !viewModel.speechManager.naturalVoiceIsUsable { viewModel.speechManager.retryNaturalVoice() }
            viewModel.speechManager.previewNaturalVoice(text: "안녕하세요. 이 목소리로 말할게요.", voice: voice)
        }) { tr($0.english, $0.korean) }
    }

    private var naturalVoiceStatus: String {
        if let status = viewModel.engineStatus, !viewModel.engines.isReady(.voice) { return status.line }
        guard viewModel.speechManager.naturalVoiceIsUsable else {
            return "지금은 새 목소리를 쓸 수 없어 아이폰 목소리로 말해요. 목소리를 고르는 화면에서 ‘들어보기’를 누르면 다시 시도해요."
        }
        let speed = viewModel.speechManager.naturalVoiceReport.map {
            String(format: " 마지막 문장: %.1f초 길이를 %.1f초에 만들었어요.", $0.sound, $0.work)
        } ?? ""
        return "끄면 아래에서 고른 아이폰 목소리로 말해요. 사진 찍기 전 숫자 세기는 늘 아이폰 목소리예요." + speed
    }

    private static func qualityLabel(_ quality: AVSpeechSynthesisVoiceQuality, korean: Bool) -> String {
        switch quality {
        case .premium: return korean ? "프리미엄" : "Premium"
        case .enhanced: return korean ? "고품질" : "Enhanced"
        default: return korean ? "기본" : "Standard"
        }
    }

    /// Everything about when and how the app hears
    private var listeningSection: some View {
        Section {
            choice(tr("Wait for your first word", "말씀을 기다리는 시간"), $draft.listenWait, ListeningWait.choices) { tr("\(Int($0)) seconds", "\(Int($0))초") }
            VStack(alignment: .leading) {
                LabeledContent(tr("Send after speech pause", "말을 멈춘 뒤 보내기까지"), value: String(format: "%.1f s", draft.speechPauseThreshold))
                Slider(value: $draft.speechPauseThreshold, in: 0.5...4.0, step: 0.25)
            }
            Toggle(tr("Cut in while the app speaks", "말하는 중에 끼어들기"), isOn: $draft.bargeIn)
            Toggle(tr("Keep listening after the answer", "답변 후에도 잠깐 더 듣기"), isOn: $draft.autoListen)
            if draft.autoListen {
                Toggle(tr("Also after a route or YouTube (iPhone microphone)", "길 안내·유튜브를 켠 뒤에도 듣기 (아이폰 마이크)"), isOn: $draft.listenBeside)
                Toggle(tr("Conversation mode (ask follow-ups without the wake word)", "연속 대화 (한 번 부르면 이어서 질문 가능)"), isOn: $draft.conversationMode)
            }
        } footer: {
            FoldedNote(tr("Through a loudspeaker the microphone also hears the answer. Then only “그만”, “잠깐” or “\(CallNames.current.own)야” stops it. Two ways to call: Back Tap with the “\(draft.callNames.own)” shortcut, or Siri (“시리야, \(draft.callNames.own)”). Until then the app holds nothing – music, the touchpad and the Meta AI app work undisturbed; after the answer everything is handed back. ", "스피커로 들을 때는 마이크에 답변 소리도 들어와요. 그때는 “그만”, “잠깐”, “\(CallNames.current.own)야”라고 하면 멈춰요. 부르는 방법은 두 가지예요. 뒷면 탭에 연결한 “\(draft.callNames.own)” 단축어, 또는 시리(“시리야, \(draft.callNames.own)”). 부를 때까지 앱은 안경을 전혀 잡지 않아서 음악, 터치패드, Meta AI 앱이 방해받지 않고, 답변이 끝나면 모두 돌려줘요. ")
                 + (draft.connectionMode == .channel
                 ? tr("The default is the free iPhone voice. You set an ElevenLabs voice in the PC dashboard. Tip: under iOS Settings → Accessibility → Spoken Content → Voices, download a \"Premium\" voice – it sounds much more natural.", "기본은 무료 아이폰 음성이에요. ElevenLabs 음성은 PC 대시보드에서 설정해요. iOS 설정 → 손쉬운 사용 → 음성 콘텐츠 → 음성에서 “프리미엄” 음성을 받으면 훨씬 자연스러워요.")
                 : tr("Without an ElevenLabs key the free iPhone voice is used.", "ElevenLabs 키가 없으면 무료 아이폰 음성을 써요.")))
        }
    }

    /// Who speaks, and with which voice
    @ViewBuilder
    private var voicesSection: some View {
        if viewModel.usesKorean, draft.naturalVoice {
            Section(hud: "누가 말할지") {
                voiceRole("책 읽기", $draft.voiceBook)
                voiceRole("설명", $draft.voiceExplain)
                voiceRole("질문에 대한 답", $draft.voiceAnswer)
                voiceRole("안내와 물음", $draft.voiceNotice)
            }
        }
        if viewModel.usesKorean { Section(hud: "앱의 목소리") { naturalVoiceRows } }
        Section(hud: tr("Voice of the iPhone", "아이폰 목소리와 언어")) {
            voicePickerRow
            Picker(viewModel.usesKorean ? "언어" : "Language", selection: $draft.speechLanguage) {
                ForEach(ClaudeConfig.supportedLanguages, id: \.code) { Text($0.name).tag($0.code) }
            }
        }
    }

    private var powerSection: some View {
        Section(hud: tr("Power save", "절전")) {
            Toggle(tr("Keep display on while the app is open", "앱이 열려 있는 동안 화면 끄지 않기"), isOn: $draft.keepScreenOn)
            Toggle(tr("Power save (mic & camera off until you wake it)", "절전 모드 (깨울 때까지 마이크·카메라 끔)"),
                   isOn: Binding(get: { viewModel.config.powerSave }, set: { _ in viewModel.togglePowerSave() }))
        }
    }

    private var speechKeySection: some View {
        Section {
            if draft.connectionMode != .channel {
                LabeledContent(tr("ElevenLabs key", "ElevenLabs 키")) {
                    SecureField(tr("optional", "선택"), text: $draft.elevenLabsAPIKey)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                if !draft.elevenLabsAPIKey.isEmpty {
                    Picker(tr("Voice", "목소리"), selection: $draft.elevenLabsVoiceId) {
                        ForEach(ElevenLabsVoice.allVoices) { Text("\($0.name) – \($0.description)").tag($0.id) }
                    }
                }
            }
        } header: {
            HUDLabel(tr("Another voice", "다른 목소리 서비스"))
        } footer: {
            FoldedNote(tr("Without an ElevenLabs key the free iPhone voice is used.", "없어도 돼요. 넣지 않으면 앱의 목소리와 무료 아이폰 음성을 써요."))
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        Section {
            LabeledContent(tr("Version", "버전"), value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–") (build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "–"))")
            LabeledContent(viewModel.usesKorean ? "재설치 기한" : "Reinstall by",
                           value: ReinstallReminder.status(korean: viewModel.usesKorean))
            if let url = URL(string: "https://github.com/MoinMornhart/RayBanClaude") {
                Link(destination: url) { Label(tr("Project on GitHub", "GitHub 프로젝트"), systemImage: "chevron.left.forwardslash.chevron.right") }
            }
            NavigationLink(tr("License of the new voice (Supertonic 3)", "새 목소리(Supertonic 3) 라이선스")) { VoiceLicenseView() }
        } header: {
            HUDLabel(tr("About Minja", "민자 정보"))
        } footer: {
            FoldedNote(tr("Open source (MIT), fork of visionclaude. Unofficial project – not affiliated with Meta, Ray-Ban/EssilorLuxottica or Anthropic.", "오픈 소스(MIT)이며 visionclaude에서 갈라져 나온 비공식 프로젝트예요. Meta, Ray-Ban/EssilorLuxottica, Anthropic과 관계가 없어요."))
        }
    }

    private func testConnection() {
        isTesting = true
        testResult = nil
        Task {
            do {
                try await viewModel.bridge.checkAuthorized()
                testResult = (true, tr("OK – token valid", "정상 – 토큰 유효"))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch {
                testResult = (false, error.localizedDescription)
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            isTesting = false
        }
    }
}

// MARK: - License of the app's own voice

/// OpenRAIL-M asks that everybody who gets the model gets its terms with it
struct VoiceLicenseView: View {
    var body: some View {
        ScrollView {
            Text(Self.text).font(.footnote).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle("Supertonic 3")
    }

    private static let text: String = Bundle.main.url(forResource: "supertonic-LICENSE", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "OpenRAIL-M, Copyright (c) 2026 Supertone Inc."
}

// MARK: - Custom mode

struct AddCustomModeView: View {
    @ObservedObject var modeManager: ModeManager
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var selectedIcon = "star.fill"
    @State private var selectedColor = "#E87B35"
    @State private var systemPrompt = ""
    @State private var quickActionsText = ""

    private let iconOptions = [
        "star.fill", "heart.fill", "flame.fill", "leaf.fill", "hammer.fill", "paintbrush.fill", "wrench.fill", "scissors",
        "cart.fill", "bag.fill", "house.fill", "car.fill", "cross.case.fill", "stethoscope", "pill.fill", "book.fill",
        "graduationcap.fill", "music.note", "camera.fill", "fork.knife", "cup.and.saucer.fill", "pawprint.fill",
        "map.fill", "lightbulb.fill",
    ]
    private let colorOptions = [
        "#E87B35", "#EF4444", "#F59E0B", "#EAB308", "#22C55E", "#06B6D4",
        "#3B82F6", "#6366F1", "#A855F7", "#EC4899", "#F43F5E", "#84CC16",
    ]

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section(hud: tr("Name", "이름")) {
                        TextField(tr("e.g. Chef, Gardener, Tutor", "예: 요리사, 정원사, 과외 선생님"), text: $name)
                    }
                    Section(hud: tr("Icon", "아이콘")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                            ForEach(iconOptions, id: \.self) { icon in
                                let isSelected = selectedIcon == icon
                                Button { selectedIcon = icon } label: {
                                    Image(systemName: icon)
                                        .frame(width: 34, height: 34)
                                        .foregroundStyle(isSelected ? Color.white : Color.hudInk)
                                        .background(RoundedRectangle(cornerRadius: HUDMetrics.radius)
                                            .fill(isSelected ? (Color(hex: selectedColor) ?? .orange) : Color.hudSurface))
                                        .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius)
                                            .strokeBorder(isSelected ? Color.clear : Color.hudLine, lineWidth: HUDMetrics.hairline))
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                    Section(hud: tr("Color", "색상")) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                            ForEach(colorOptions, id: \.self) { hex in
                                Button { selectedColor = hex } label: {
                                    Circle()
                                        .fill(Color(hex: hex) ?? .orange)
                                        .frame(width: 34, height: 34)
                                        .overlay(Circle().strokeBorder(.white, lineWidth: selectedColor == hex ? 3 : 0))
                                }
                                .buttonStyle(.press)
                            }
                        }
                    }
                    Section {
                        TextEditor(text: $systemPrompt)
                            .frame(minHeight: 110)
                            .scrollContentBackground(.hidden)
                    } header: {
                        HUDLabel(tr("Instructions for Claude", "Claude에게 줄 지시"))
                    } footer: {
                        FoldedNote(tr("Describe the field of expertise and answer style, e.g. \"You are a chef. Identify ingredients and suggest quick dishes.\"", "전문 분야와 답변 방식을 적어 주세요. 예: “너는 요리사야. 재료를 알아보고 빠르게 만들 수 있는 요리를 제안해 줘.”"))
                    }
                    Section {
                        TextField(tr("What is this?, How do I cook this?", "이게 뭐야?, 이건 어떻게 요리해?"), text: $quickActionsText)
                    } header: {
                        HUDLabel(tr("Quick commands (comma-separated)", "빠른 질문 (쉼표로 구분)"))
                    }
                }
                .hudSection()
            }
            .hudList()
            .navigationTitle(tr("New mode", "새 모드"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(tr("Cancel", "취소")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(tr("Save", "저장")) { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty
                                  || systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        let actions = quickActionsText.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        modeManager.addCustomMode(
            name: name.trimmingCharacters(in: .whitespaces),
            icon: selectedIcon,
            color: selectedColor,
            prompt: systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            quickActions: actions
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Glasses guide

struct RayBanInstructionsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section(hud: tr("Requirements", "준비물")) {
                        Text(tr("Ray-Ban Meta (Gen 2 or Gen 1), Oakley Meta or Meta Ray-Ban Display", "Ray-Ban Meta(2세대·1세대), Oakley Meta 또는 Meta Ray-Ban Display"))
                        Text(tr("Meta AI app (version 290 or later) – glasses paired there", "Meta AI 앱(버전 290 이상) – 안경이 이 앱에 연결되어 있어야 해요"))
                        Text(tr("Current glasses firmware (V128 or later) – the Meta AI app prompts for updates", "최신 안경 펌웨어(V128 이상) – Meta AI 앱이 업데이트를 안내해요"))
                        linkRow(tr("Get the Meta AI app", "Meta AI 앱 받기"), "https://apps.apple.com/app/meta-ai/id1662457680")
                    }
                    Section(hud: tr("1 · Turn on developer mode", "1 · 개발자 모드 켜기")) {
                        step(1, tr("Meta AI app → Settings → your glasses → Developer mode → on", "Meta AI 앱 → 설정 → 내 안경 → 개발자 모드 → 켬"))
                        step(2, tr("Restart the glasses: hold the button for 15 seconds, then press briefly", "안경 다시 시작: 버튼을 15초간 누른 뒤 짧게 한 번 눌러요"))
                        Text(tr("Developer mode can switch itself off after firmware updates – if so, turn it on again.", "펌웨어 업데이트 뒤에는 개발자 모드가 꺼질 수 있어요. 그러면 다시 켜 주세요."))
                            .font(.caption).foregroundStyle(Color.hudMuted)
                    }
                    Section(hud: tr("2 · Connect in Minja", "2 · 민자에서 연결")) {
                        step(3, tr("Settings → \"Connect glasses via Meta AI\"", "설정 → “Meta AI로 안경 연결”"))
                        step(4, tr("In the Meta AI app tap \"Allow\" – you will land back here", "Meta AI 앱에서 “허용”을 누르면 이 앱으로 돌아와요"))
                        step(5, tr("Tap ··· at the top right, choose the glasses camera and confirm the camera permission", "오른쪽 위 ··· 버튼에서 카메라를 “Meta 안경”으로 바꾸고 카메라 권한을 확인해요"))
                    }
                    Section(hud: tr("Tips for Gen 2", "사용 팁")) {
                        Text(tr("Unfold the temples – the stream stops when they are closed (it restarts automatically when you open them).", "안경다리를 펼쳐 주세요. 접으면 영상이 멈추고, 다시 펼치면 자동으로 이어져요."))
                        Text(tr("One tap on the touchpad pauses the connection, another resumes it.", "터치패드를 한 번 탭하면 연결이 일시 정지되고, 다시 탭하면 이어져요."))
                        Text(tr("Claude can take a sharp photo with the glasses on its own, e.g. to read text.", "글자를 읽어야 할 때처럼 필요하면 Claude가 스스로 안경으로 선명한 사진을 찍어요."))
                        Text(tr("Below 10 % battery the glasses refuse the camera stream.", "배터리가 10% 아래면 안경이 카메라 영상을 보내지 않아요."))
                    }
                    Section(hud: tr("Problems?", "문제가 있나요?")) {
                        Text(tr("No glasses found: switched on, temples open, connected in the Meta AI app?", "안경을 찾지 못할 때: 전원이 켜져 있는지, 안경다리가 펼쳐져 있는지, Meta AI 앱에 연결되어 있는지 확인하세요."))
                        Text(tr("\"Device not available\": switch the glasses off and on, then connect again.", "“Device not available”이 뜰 때: 안경을 껐다 켠 뒤 다시 연결하세요."))
                        linkRow(tr("Meta Wearables docs", "Meta Wearables 문서"), "https://wearables.developer.meta.com/docs/develop/")
                    }
                }
                .hudSection()
            }
            .hudList()
            .navigationTitle(tr("Set up Ray-Ban Meta", "Meta 안경 설정"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(tr("Done", "완료")) { dismiss() }.fontWeight(.semibold) }
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            HUDStepBadge(number: number)
            Text(text)
        }
    }

    @ViewBuilder
    private func linkRow(_ title: String, _ urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(destination: url) { Label(title, systemImage: "arrow.up.right.square") }
        }
    }
}

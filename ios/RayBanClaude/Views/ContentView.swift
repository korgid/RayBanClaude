import SwiftUI
import AVFoundation
import PhotosUI

/// Main screen, built like the Claude app: menu on the left, conversation on a white page, one round input field and
/// the app's functions as round buttons below it.
struct ContentView: View {
    @ObservedObject var viewModel: SessionViewModel
    @ObservedObject private var playlists = YouTubePlaylists.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// All buttons of the reading's player, or one row of them
    @AppStorage("RayBanClaudeReadingPlayerOpen") private var storedPlayerOpen = false
    private var playerOpen: Bool {
        get { DemoMode.isActive ? DemoMode.showReadingOpen : storedPlayerOpen }
        nonmutating set { storedPlayerOpen = newValue }
    }
    /// The conversation instead of the text, while a book is read
    @State private var showsChat = false
    @State private var page: AppPage?
    @State private var menuOpen = false
    @State private var textInput = ""
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var showPhotoPicker = false
    @State private var hasRequestedPermissions = false
    @State private var noticeCount = 0
    private static let shortestNotice = 3.0
    private static let longestNotice = 12.0
    private static let secondsPerLetter = 0.12
    /// Pictures chosen a moment ago are still on their way out of the photo library
    @State private var isAttaching = false
    private static let attachStep: UInt64 = 200_000_000
    private static let attachMaxSteps = 100
    /// "Somewhere else": the field asks for a destination, and what is typed is sent as a route
    @State private var askingDestination = false
    @FocusState private var fieldFocused: Bool
    private let hearingClock = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    private let appearanceClock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        screen
            .sheet(item: messageDraftBinding) { draft in
                MessageComposeView(draft: draft) { viewModel.phoneActions.messageDraft = nil }
                    .ignoresSafeArea()
            }
            .sheet(item: $page) { pageView($0) }
            .fullScreenCover(isPresented: $viewModel.wantsBookCamera) { BookCameraView(viewModel: viewModel, onPicture: { viewModel.bookPhotographed($0) }, onClose: { viewModel.bookCameraClosed(byItself: $0) }) }
            .photosPicker(isPresented: $showPhotoPicker, selection: $pickedPhotos,
                          maxSelectionCount: SessionViewModel.maxAttachedPhotos, matching: .images)
            .onChange(of: pickedPhotos) { _, items in attach(items) }
            .alert(tr("Pair with PC?", "PC와 연결할까요?"), isPresented: pairingBinding) {
                Button(tr("Pair", "연결")) { viewModel.confirmPairing() }
                Button(tr("Cancel", "취소"), role: .cancel) { viewModel.pendingPairing = nil }
            } message: {
                Text(pairingMessage)
            }
            .onChange(of: viewModel.wantedPage) { _, wanted in
                guard let wanted else { return }
                page = wanted
                viewModel.wantedPage = nil
            }
            // The next book opens with its text again
            .onChange(of: viewModel.reading == nil) { _, over in if over { showsChat = false } }
            .onChange(of: viewModel.notice) { _, notice in hideNoticeLater(notice) }
            .onAppear {
                // Default: the iPhone may lock – the app keeps listening through the glasses (pocket mode)
                UIApplication.shared.isIdleTimerDisabled = viewModel.config.keepScreenOn
                AppearanceController.apply(viewModel.config)
                if DemoMode.showSettings { page = .settings }
                if DemoMode.showPlaylists { page = .playlists }
                if DemoMode.showMenu || DemoMode.showOtherGroups { menuOpen = true }
            }
            .onChange(of: viewModel.config.keepScreenOn) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .onChange(of: scenePhase) { _, phase in
                viewModel.scenePhaseChanged(phase)
                if phase == .active {
                    AppearanceController.apply(viewModel.config)
                }
            }
            // Light or dark: at once when the setting changes, and every half minute for "by time of day"
            .onChange(of: viewModel.config.appearanceMode) { _, _ in AppearanceController.apply(viewModel.config) }
            .onChange(of: viewModel.config.lightFromMinutes) { _, _ in AppearanceController.apply(viewModel.config) }
            .onChange(of: viewModel.config.darkFromMinutes) { _, _ in AppearanceController.apply(viewModel.config) }
            .onReceive(hearingClock) { _ in viewModel.refreshHearing() }
            .onChange(of: viewModel.state) { viewModel.refreshHearing() }
            .onReceive(appearanceClock) { _ in AppearanceController.apply(viewModel.config) }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .task { await requestPermissionsAndConnect() }
    }

    // MARK: - Layout

    /// The menu pushes the page to the right, a strip of it stays visible: a tap or a swipe there closes the menu
    private var screen: some View {
        GeometryReader { geometry in
            let menuWidth = min(geometry.size.width * 0.88, 360)
            ZStack(alignment: .leading) {
                mainColumn
                    .background(Color.hudBackground.ignoresSafeArea())
                    .overlay {
                        if menuOpen {
                            Color.hudBackground.opacity(0.5)
                                .ignoresSafeArea()
                                .contentShape(Rectangle())
                                .onTapGesture { setMenu(false) }
                                .accessibilityLabel(tr("Close menu", "메뉴 닫기"))
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                    .offset(x: menuOpen ? menuWidth : 0)
                if menuOpen {
                    SideMenu(viewModel: viewModel, onTap: run)
                        .frame(width: menuWidth)
                        .transition(.move(edge: .leading))
                }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                if menuOpen, drag.translation.width < -40 { setMenu(false) }
                if !menuOpen, drag.startLocation.x < 28, drag.translation.width > 40 { setMenu(true) }
            })
        }
        .background(Color.hudBackground.ignoresSafeArea())
    }

    /// The text of the book instead of the conversation
    private var showsPage: Bool {
        viewModel.reading != nil && viewModel.config.readingMode != .own && !viewModel.readingText.pages.isEmpty && !showsChat
    }
    /// One row of buttons below the text, nothing else
    private var isReadingOnly: Bool { showsPage && !playerOpen && !fieldFocused }

    private func setMenu(_ open: Bool) {
        fieldFocused = false
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { menuOpen = open }
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle().fill(Color.hudLineStrong).frame(height: 0.5)
            conversation
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) { cameraPreview.padding(12) }
            if !viewModel.phoneActions.timers.isEmpty {
                TimersBar(timers: viewModel.phoneActions.timers) { viewModel.phoneActions.cancel($0) }.padding(.top, 6)
            }
            promptCards
            bannerStack
            if !isReadingOnly { inputBar.padding(.horizontal, 16).padding(.top, 10) }
            if !fieldFocused, !isReadingOnly { functionButtons.padding(.top, 12) }
        }
        .padding(.bottom, 8)
        .animation(.easeInOut(duration: 0.2), value: viewModel.state)
        .animation(.easeInOut(duration: 0.2), value: viewModel.errorMessage)
        .animation(.easeInOut(duration: 0.2), value: viewModel.pendingPermission)
    }

    // MARK: - Top bar

    private var topBar: some View {
        ZStack {
            // Between the menu on the left and the two buttons on the right
            statusLine.padding(.leading, 50).padding(.trailing, 94)
            HStack(spacing: 0) {
                Button {
                    haptic()
                    setMenu(true)
                } label: {
                    // The Claude app's menu sign: a long line over a short one
                    VStack(alignment: .leading, spacing: 7) {
                        Capsule().frame(width: 19, height: 2)
                        Capsule().frame(width: 12, height: 2)
                    }
                    .foregroundStyle(Color.hudInk)
                    .frame(width: HUDMetrics.button, height: HUDMetrics.button)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(tr("Menu", "메뉴"))
                Spacer()
                Button {
                    run(.newConversation)
                } label: {
                    topIcon("square.and.pencil")
                }
                .accessibilityLabel(tr("Reset conversation", "대화 새로 시작"))
                moreMenu
            }
        }
        .buttonStyle(.press)
        .menuStyle(.button)
        .padding(.horizontal, 6)
    }

    private func topIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 20))
            .foregroundStyle(Color.hudInk)
            .frame(width: HUDMetrics.button, height: HUDMetrics.button)
            .contentShape(Rectangle())
    }

    /// Everything that is needed now and then: camera, power save, settings
    private var moreMenu: some View {
        Menu {
            Picker(tr("Camera", "카메라"), selection: $viewModel.activeFrameSource) {
                ForEach(FrameSourceType.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            if !viewModel.config.talkInClaude { modeMenus }
            Button { viewModel.togglePowerSave() } label: {
                Label(viewModel.config.powerSave ? tr("End power save", "절전 끄기") : tr("Power save", "절전 켜기"), systemImage: "moon")
            }
            Button { page = .settings } label: { Label(tr("Settings", "설정"), systemImage: "gearshape") }
        } label: {
            topIcon("ellipsis.circle")
        }
        .accessibilityLabel(tr("More", "더 보기"))
    }

    /// Expert modes and their ready-made questions – only when conversations take place in this app
    @ViewBuilder
    private var modeMenus: some View {
        Menu(tr("Mode", "모드")) {
            ForEach(viewModel.modeManager.visibleModes) { mode in
                Button { viewModel.modeManager.setActiveMode(mode) } label: {
                    Label(mode.title(korean: viewModel.usesKorean),
                          systemImage: viewModel.modeManager.activeMode.id == mode.id ? "checkmark" : mode.icon)
                }
            }
        }
        Menu(tr("Quick questions", "빠른 질문")) {
            ForEach(viewModel.modeManager.activeMode.actions(korean: viewModel.usesKorean), id: \.self) { action in
                Button(action) { Task { await viewModel.sendText(action) } }
            }
        }
    }

    private var statusLine: some View {
        Button(action: micTapped) { statusText }
            .buttonStyle(.press)
            // Not `disabled`: iOS turns that pale, and it was hardest to read just while the app was listening
            .allowsHitTesting(canTapStatus)
    }

    /// The line says "눌러서 말하기" only when a tap does that
    private var canTapStatus: Bool {
        switch viewModel.state {
        case .idle, .standby: return viewModel.hearing.canBeTapped && !viewModel.config.powerSave
        case .disconnected: return true
        default: return false
        }
    }

    private var statusText: some View {
        HStack(spacing: 5) {
            if let sign = stateSign {
                Image(systemName: sign).font(.system(size: 12, weight: .semibold)).foregroundStyle(stateColor)
            } else {
                Circle().fill(stateColor).frame(width: 6, height: 6)
            }
            Text(stateText).lineLimit(1).minimumScaleFactor(0.7)
            if viewModel.activeFrameSource == .rayBan {
                BatteryBadge(rayBanManager: viewModel.rayBanManager)
            }
        }
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(viewModel.hearing.isOn ? Color.hudInk : Color.hudMuted)
        .frame(minHeight: HUDMetrics.button)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Whether the microphone is on is seen without reading
    private var stateSign: String? {
        guard !viewModel.config.powerSave, !viewModel.musicYield else { return nil }
        switch viewModel.state {
        case .idle, .standby, .listening: return viewModel.hearing.isOn ? "mic.fill" : "mic.slash.fill"
        default: return nil
        }
    }

    private var stateText: String {
        if viewModel.config.powerSave { return tr("Power save", "절전 중") }
        if viewModel.musicYield { return tr("Music – resting", "음악 재생 중 · 쉬는 중") }
        switch viewModel.state {
        case .idle, .standby:
            return tr(viewModel.hearing.english(name: CallNames.current.own), viewModel.hearing.korean(name: CallNames.current.own))
        case .listening:
            let hearing = viewModel.hearing.isOn ? viewModel.hearing : .starting
            return tr(hearing.english(name: CallNames.current.own), hearing.korean(name: CallNames.current.own))
        default: return viewModel.state.label
        }
    }

    private var stateColor: Color {
        switch viewModel.state {
        case .disconnected: return .hudBad
        case .idle, .standby, .listening: return viewModel.hearing.isOn ? .hudOK : .hudMuted
        case .thinking: return .hudWarn
        case .speaking: return .hudSwitch
        }
    }

    // MARK: - Conversation

    @ViewBuilder
    private var conversation: some View {
        if showsPage {
            ReadingPageView(viewModel: viewModel, showsChat: $showsChat)
        } else if viewModel.transcript.isEmpty, viewModel.currentTranscription.isEmpty {
            ScrollView(.vertical, showsIndicators: false) { welcome }
                .scrollDismissesKeyboard(.interactively)
        } else {
            TranscriptView(messages: viewModel.transcript, live: viewModel.currentTranscription, fileRequest: viewModel.bridge.fileRequest)
        }
    }

    /// First screen: what can be said, with the same icons as the round buttons below
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(tr("What can I do for you?", "무엇을 해 드릴까요?"))
                .font(.system(size: 28, weight: .medium, design: .serif))
                .foregroundStyle(Color.hudInk)
                .accessibilityAddTraits(.isHeader)
            if !DemoMode.isActive && !viewModel.canTalk && !viewModel.config.isConfigured && !viewModel.config.hasDirectKey { pairingHint }
            example("book", tr("Reading", "독서"), tr("“Start reading”", "“독서시작”"))
            example("figure.walk", tr("Stories for a walk", "산책 이야기"), tr("In the menu", "“산책 이야기 들려줘”"))
            example("location", tr("Directions", "길 안내"), tr("“Take me to work”", "“회사로 안내해 줘”"))
            example("calendar", tr("Calendar", "구글 일정"), tr("“Take me to my next appointment”", "“다음 일정 장소로 안내해 줘”"))
            if AppFeatures.meetingListening {
                example("waveform.badge.mic", tr("Meeting listening", "회의듣기"), tr("“Start listening to the meeting”", "“회의듣기 시작”"))
                example("globe", tr("Live translation", "실시간 번역"), tr("“Start live translation”", "“실시간 번역 시작”"))
            }
            example("camera", tr("Photos", "사진 분석"), tr("“What is this?”", "“이게 뭐야?”"))
            if AppFeatures.youTube {
                example("play.rectangle", tr("YouTube", "유튜브"), tr("“Shuffle my favourite instrumentals”", "“좋아하는 연주곡 섞어서 틀어 줘”"))
            }
            example("hifispeaker", tr("Glasses and other Bluetooth", "안경·블루투스 전환"), tr("“Listen on the glasses”", "“안경으로 듣기”"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 36)
    }

    private func example(_ icon: String, _ title: String, _ words: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(Color.hudInk).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body).foregroundStyle(Color.hudInk)
                Text(words).font(.subheadline).foregroundStyle(Color.hudMuted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Camera

    @ViewBuilder
    private var cameraPreview: some View {
        // While reading it would lie over the text
        if viewModel.reading != nil {
            EmptyView()
        } else if viewModel.activeFrameSource == .rayBan {
            GlassesPreview(rayBanManager: viewModel.rayBanManager)
        } else if !AppFeatures.essentialsOnly, viewModel.frameSourceStatus.isConnected {
            CameraPreviewView(session: viewModel.cameraManager.captureSession).cameraCard()
        }
    }

    // MARK: - Pages and functions

    @ViewBuilder
    private func pageView(_ page: AppPage) -> some View {
        switch page {
        case .settings:
            SettingsView(viewModel: viewModel, costTracker: viewModel.costTracker, rayBanManager: viewModel.rayBanManager, modeManager: viewModel.modeManager)
        case .meetings:
            sheetPage { MeetingsView(store: viewModel.meetingStore, korean: viewModel.usesKorean, makeSummary: viewModel.makeSummary) }
        case .places:
            sheetPage { PlacesView(store: viewModel.places) }
        case .playlists:
            sheetPage { YouTubePlaylistsView(playlists: .shared) }
        case .readings:
            sheetPage { ReadingRecordsView(viewModel: viewModel) }
        }
    }

    private func sheetPage<Page: View>(@ViewBuilder _ content: () -> Page) -> some View {
        NavigationStack {
            content()
                .hudList()
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button(tr("Done", "완료")) { page = nil }.fontWeight(.semibold) }
                }
        }
    }

    /// The side menu and the round buttons lead here. Nothing new happens to microphone or sound: these are the same
    /// ways a spoken or typed command takes.
    private func run(_ tap: FunctionTap) {
        haptic()
        if menuOpen { setMenu(false) }
        if case .routeElsewhere = tap {} else { askingDestination = false }
        switch tap {
        case .route(let kind):
            // Without an address there is nothing to drive to: ask for it at once
            guard viewModel.places.places[kind] != nil else { page = .places; return }
            send(kind == .home ? tr("Take me home.", "집으로 안내해 줘.") : tr("Take me to work.", "회사로 안내해 줘."))
        case .routeToEvent:
            send(tr("Take me to the place of my next appointment.", "다음 일정 장소로 안내해 줘."))
        case .routeElsewhere:
            askingDestination = true
            // The keyboard comes only once the menu is gone
            Task {
                try? await Task.sleep(nanoseconds: 400_000_000)
                fieldFocused = true
            }
        case .meeting:
            // The other one is running: it is not ended by the wrong button, the notice says what runs
            if viewModel.meetingActive, !viewModel.interpretingOnly { viewModel.stopMeeting() } else { viewModel.notice = viewModel.startMeeting() }
        case .interpret:
            if viewModel.interpretingOnly { viewModel.stopMeeting() }
        case .interpretFrom(let language):
            viewModel.notice = viewModel.startMeeting(interpretOnly: true, language: language)
        case .photoWithGlasses:
            send(tr("Take a photo and explain what this is.", "사진 찍어서 이게 뭔지 설명해 줘."))
        case .photoFromLibrary:
            showPhotoPicker = true
        case .reading:
            viewModel.toggleReading()
        case .read(let style):
            viewModel.read(style)
        case .collectPages:
            Task { await viewModel.collectPages() }
        case .walk(let minutes):
            viewModel.startWalk(minutes: minutes)
        case .endWalk:
            viewModel.endWalk()
        case .listeningPlace:
            viewModel.toggleListeningPlace()
        case .playlist(let name, let shuffle):
            send(shuffle ? tr("Play my YouTube playlist \(name) shuffled.", "유튜브 \(name) 재생목록 섞어서 틀어 줘.")
                         : tr("Play my YouTube playlist \(name).", "유튜브 \(name) 재생목록 틀어 줘."))
        case .talk:
            viewModel.talkWithClaude()
        case .open(let target):
            page = target
        case .newConversation:
            viewModel.resetConversation()
        }
    }

    private func send(_ text: String) {
        Task {
            var steps = 0
            while isAttaching, steps < Self.attachMaxSteps {
                try? await Task.sleep(nanoseconds: Self.attachStep)
                steps += 1
            }
            await viewModel.sendText(text)
        }
    }

    /// The row of round buttons at the bottom; a function that is switched on is filled (seven fit on an iPhone SE only at one width)
    private var functionButtons: some View {
        HStack(spacing: 0) {
            // First and with one tap: whoever sits down with a book opens the app only for this (user, 2026-12-31)
            Button { run(.reading) } label: { roundIcon("book", on: viewModel.reading != nil) }
                .accessibilityLabel(viewModel.reading != nil ? tr("End reading", "독서 끝내기") : tr("Start reading", "독서 시작"))
            Spacer(minLength: 0)
            Menu {
                Button { run(.route(.home)) } label: { Label(tr("Home", "집으로"), systemImage: "house") }
                Button { run(.route(.work)) } label: { Label(tr("Work", "회사로"), systemImage: "building.2") }
                Button { run(.routeToEvent) } label: { Label(tr("Next appointment", "다음 일정 장소로"), systemImage: "calendar") }
                Button { run(.routeElsewhere) } label: { Label(tr("Somewhere else", "다른 곳으로"), systemImage: "magnifyingglass") }
            } label: { roundIcon("location") }
                .accessibilityLabel(tr("Directions", "길 안내"))
            Spacer(minLength: 0)
            if AppFeatures.meetingListening {
                Button { run(.meeting) } label: { roundIcon("waveform.badge.mic", on: viewModel.meetingActive && !viewModel.interpretingOnly) }
                    .accessibilityLabel(viewModel.meetingActive && !viewModel.interpretingOnly ? tr("End meeting listening", "회의듣기 끝내기") : tr("Start meeting listening", "회의듣기 시작"))
                Spacer(minLength: 0)
                if viewModel.interpretingOnly {
                    Button { run(.interpret) } label: { roundIcon("globe", on: true) }
                        .accessibilityLabel(tr("End live translation", "실시간 번역 끝내기"))
                } else {
                    Menu {
                        ForEach(InterpretLanguage.allCases, id: \.self) { language in
                            Button(tr(language.english, language.korean)) { run(.interpretFrom(language)) }
                        }
                    } label: { roundIcon("globe") }
                        .accessibilityLabel(tr("Start live translation", "실시간 번역 시작"))
                }
                Spacer(minLength: 0)
            }
            Menu {
                Button { run(.photoWithGlasses) } label: { Label(tr("Take one and explain it", "찍어서 설명 듣기"), systemImage: "eyeglasses") }
                Button { run(.photoFromLibrary) } label: { Label(tr("Choose from the library", "사진첩에서 고르기"), systemImage: "photo.on.rectangle") }
            } label: { roundIcon("camera") }
                .accessibilityLabel(tr("Photos", "사진 분석"))
            Spacer(minLength: 0)
            if AppFeatures.youTube {
                youTubeButton
                Spacer(minLength: 0)
            }
            Button { run(.listeningPlace) } label: {
                roundIcon(viewModel.listeningPlace == .glasses ? "eyeglasses" : "hifispeaker", on: viewModel.listeningPlace == .glasses)
            }
            .accessibilityLabel(viewModel.listeningPlace == .glasses ? tr("Sound: glasses", "안경으로 듣는 중") : tr("Sound: other Bluetooth", "다른 블루투스로 듣는 중"))
            .accessibilityHint(viewModel.listeningPlace == .glasses ? tr("Switches to the other Bluetooth device", "누르면 다른 블루투스 기기로 바꿔요") : tr("Switches to the glasses", "누르면 안경으로 바꿔요"))
        }
        .buttonStyle(.press)
        .menuStyle(.button)
        .frame(maxWidth: 420)
        .padding(.horizontal, 14)
    }

    /// The registered playlists, each in order or shuffled; without one, straight to the page where they are registered
    @ViewBuilder
    private var youTubeButton: some View {
        if playlists.items.isEmpty {
            Button { run(.open(.playlists)) } label: { roundIcon("play.rectangle") }
                .accessibilityLabel(tr("Register a YouTube playlist", "유튜브 재생목록 등록"))
        } else {
            Menu {
                ForEach(playlists.items) { item in
                    Menu(item.name) {
                        Button { run(.playlist(item.name, shuffle: false)) } label: { Label(tr("In order", "차례대로"), systemImage: "play") }
                        Button { run(.playlist(item.name, shuffle: true)) } label: { Label(tr("Shuffled", "섞어서"), systemImage: "shuffle") }
                    }
                }
                Button { run(.open(.playlists)) } label: { Label(tr("Manage playlists", "재생목록 관리"), systemImage: "pencil") }
            } label: { roundIcon("play.rectangle") }
                .accessibilityLabel(tr("YouTube", "유튜브"))
        }
    }

    private func roundIcon(_ name: String, on: Bool = false) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: on ? .semibold : .regular))
            .symbolVariant(on ? .fill : .none)
            .foregroundStyle(Color.hudInk)
            .frame(width: HUDMetrics.button, height: HUDMetrics.button)
            .background(on ? Color.hudFillStrong : Color.hudFill, in: Capsule())
            .contentShape(Capsule())
    }

    /// Follow-up questions: call/message/navigation and tool approvals
    private var promptCards: some View {
        VStack(spacing: 0) {
            if let confirmation = viewModel.phoneActions.confirmation {
                ActionConfirmationCard(confirmation: confirmation,
                                       onSelect: { viewModel.confirmAction($0) },
                                       onCancel: { viewModel.dismissAction() })
                    .padding(.horizontal, 16).padding(.top, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let request = viewModel.pendingPermission {
                PermissionCard(request: request) { allow in
                    Task { await viewModel.answerPermission(request, allow: allow) }
                }
                .padding(.horizontal, 16).padding(.top, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var bannerStack: some View {
        VStack(spacing: 0) {
            if let code = viewModel.codeToast {
                codeToastBanner(code).padding(.horizontal, 16).padding(.top, 6)
            }
            if viewModel.meetingActive {
                meetingBanner.padding(.horizontal, 16).padding(.top, 6)
            }
            if let reading = viewModel.reading {
                readingBanner(reading).padding(.horizontal, 16).padding(.top, 6)
            }
            if let walk = viewModel.walk {
                walkBanner(walk).padding(.horizontal, 16).padding(.top, 6)
            }
            if let engines = viewModel.engineStatus {
                EngineBanner(viewModel: viewModel, status: engines).padding(.horizontal, 16).padding(.top, 6)
            }
            if let warning = viewModel.reinstallWarning {
                noticeBanner(warning).padding(.horizontal, 16).padding(.top, 6)
            }
            if let notice = viewModel.notice {
                noticeBanner(notice).padding(.horizontal, 16).padding(.top, 6)
            }
            if let error = viewModel.errorMessage {
                errorBanner(error).padding(.horizontal, 16).padding(.top, 6)
            }
        }
    }

    // MARK: - Bindings and flows

    private var messageDraftBinding: Binding<MessageDraft?> {
        Binding(get: { viewModel.phoneActions.messageDraft }, set: { viewModel.phoneActions.messageDraft = $0 })
    }

    private var pairingBinding: Binding<Bool> {
        Binding(get: { viewModel.pendingPairing != nil }, set: { if !$0 { viewModel.pendingPairing = nil } })
    }

    private var pairingMessage: String {
        let host = viewModel.pendingPairing?.host ?? ""
        let port = viewModel.pendingPairing.map { String($0.port) } ?? ""
        return tr("Minja will connect to \(host):\(port). Only confirm if you just scanned the QR code in your own dashboard.", "민자가 \(host):\(port)에 연결해요. 본인 대시보드의 QR 코드를 방금 스캔한 경우에만 확인하세요.")
    }

    private func hideNoticeLater(_ notice: String?) {
        guard let notice else { return }
        // Long enough to be read, and the clock of an earlier notice does not take this one away
        noticeCount += 1
        let count = noticeCount
        let seconds = min(max(Self.shortestNotice, Double(notice.count) * Self.secondsPerLetter), Self.longestNotice)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            if noticeCount == count, viewModel.notice == notice { viewModel.notice = nil }
        }
    }

    private func requestPermissionsAndConnect() async {
        guard !hasRequestedPermissions, !DemoMode.isActive else { return }
        hasRequestedPermissions = true
        let mayHear = await viewModel.speechManager.requestAuthorization()
        // Without the microphone everything that is typed or tapped still works
        await viewModel.connect()
        // Once, on the screen – afterwards the calendar works by voice with the iPhone locked
        if AppFeatures.offers(tool: "calendar") { await viewModel.phoneActions.calendar.askForAccessIfNeeded() }
        await viewModel.phoneActions.inbox.prepare()
        if !mayHear {
            viewModel.errorMessage = tr("Microphone/speech recognition not allowed – enable it in iOS Settings", "마이크·음성 인식이 허용되지 않았어요 – iOS 설정에서 허용해 주세요")
        }
    }

    private var pairingHint: some View {
        HStack(spacing: 12) {
            Image(systemName: "key.viewfinder")
                .font(.system(size: 26))
                .foregroundStyle(Color.hudCyan)
                .hudGlow()
            VStack(alignment: .leading, spacing: 4) {
                Text("API 키를 넣어 주세요")
                    .font(.hudDisplay(14))
                    .foregroundStyle(Color.hudInk)
                Text("설정 → 고급 설정 → 클로드 키와 요금에 Anthropic API 키(sk-ant-로 시작)를 넣으면 바로 쓸 수 있어요.")
                    .font(.caption)
                    .foregroundStyle(Color.hudMuted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hudPanel(border: .hudLineStrong, glow: .hudGlow, accent: .hudCyan)
    }

    // MARK: - Banner

    private func codeToastBanner(_ code: DetectedCode) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "qrcode").foregroundStyle(Color.hudOK).hudGlow(.hudOK, radius: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(code.typeLabel)
                    .font(.hudMono(10, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(Color.hudOK.opacity(0.85))
                Text(code.value).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.hudInk).lineLimit(2)
            }
            Spacer()
            Button { viewModel.copyCodeToClipboard(code) } label: {
                Image(systemName: "doc.on.doc")
                    .foregroundStyle(Color.hudOK)
                    .frame(width: 30, height: 30)
                    .hudPanel(border: Color.hudOK.opacity(0.5))
            }
            .accessibilityLabel(tr("Copy code", "코드 복사"))
            Button { viewModel.sendCodeToChat(code) } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.hudBackground)
                    .frame(width: 30, height: 30)
                    .background(Color.hudOK, in: RoundedRectangle(cornerRadius: HUDMetrics.radius))
                    .hudGlow(.hudOK)
            }
            .accessibilityLabel(tr("Send code to Claude", "코드를 Claude에게 보내기"))
        }
        .buttonStyle(.press)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .hudPanel(border: Color.hudOK.opacity(0.5), accent: .hudOK)
    }

    private var meetingBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: viewModel.interpretingOnly ? "globe" : "waveform.badge.mic").foregroundStyle(Color.hudGold)
                Text(viewModel.interpretingOnly
                     ? tr("Live translation · \(viewModel.meetingHeardCount) pieces heard", "실시간 번역 중 · 받아쓴 말 \(viewModel.meetingHeardCount)개")
                     : tr("Meeting listening · \(viewModel.meetingHeardCount) pieces heard", "회의듣기 중 · 받아쓴 말 \(viewModel.meetingHeardCount)개"))
                    .font(.hudMono(11, weight: .medium))
                    .foregroundStyle(Color.hudInk)
                Spacer()
                Button(viewModel.usesKorean ? "끝내기" : "End") { viewModel.stopMeeting() }
                    .font(.hudMono(11, weight: .medium))
                    .foregroundStyle(Color.hudGold)
            }
            // The last words written down – proof that the app is really hearing the meeting
            Text(viewModel.meetingLastHeard.isEmpty
                 ? (viewModel.usesKorean ? "아직 들린 말이 없어요" : "Nothing heard yet")
                 : viewModel.meetingLastHeard)
                .font(.hudMono(11))
                .foregroundStyle(Color.hudMuted)
                .lineLimit(2)
        }
        .buttonStyle(.press)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .hudPanel(border: .hudGold)
    }

    /// Large enough to be hit while walking
    private func walkBanner(_ walk: WalkTelling) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "figure.walk").foregroundStyle(Color.hudOK)
                Text(walk.story?.title ?? tr("Stories for a walk", "산책 이야기")).font(.body.weight(.medium)).lineLimit(2)
                Spacer()
                Text(verbatim: "\(walk.number)/\(walk.stories.count)").font(.hudMono(12)).foregroundStyle(Color.hudMuted)
                    .accessibilityLabel(tr("Story \(walk.number) of \(walk.stories.count)", "이야기 \(walk.stories.count)편 중 \(walk.number)번째"))
            }
            .foregroundStyle(Color.hudInk)
            HStack(spacing: 0) {
                walkButton("backward.end.fill", tr("From the start", "처음부터")) { viewModel.walkJump(.previous) }
                walkButton(walk.isHeld ? "play.fill" : "pause.fill", walk.isHeld ? tr("Play", "이어 듣기") : tr("Stop", "멈춤")) { viewModel.toggleWalk() }
                walkButton("forward.end.fill", tr("Next story", "다음 이야기")) { viewModel.walkJump(.next) }.disabled(!walk.canGoOn)
                walkButton("xmark", tr("End", "끝내기")) { viewModel.endWalk() }
            }
            .buttonStyle(.press)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .hudPanel(border: Color.hudOK.opacity(0.5), glow: .clear, tint: .hudOK)
    }

    private func walkButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 20, weight: .semibold)).frame(height: 26)
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Color.hudInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
    }

    private func readingBanner(_ reading: ReadingSession) -> some View {
        let (minutes, photos) = (viewModel.config.readingMinutes, viewModel.triesSharp ? viewModel.config.readingPhotos : viewModel.config.readingSmallPhotos)
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "book").foregroundStyle(Color.hudViolet)
                Text(reading.isPaused
                     ? tr("Reading paused", "독서 잠시 멈춤")
                     : viewModel.readingHeld ? tr("Stopped", "멈춰 있어요")
                     : viewModel.readingIsOver ? tr("Page read to the end", "이 쪽은 다 읽었어요")
                     : viewModel.config.readingMode != .explain
                        ? tr(viewModel.config.readingStyle.english, viewModel.config.readingStyle.korean)
                        : viewModel.config.readingDelay == ReadingPlanner.onRequest ? tr("Reading · say “explain” · \(reading.explanations) explained", "독서 중 · “설명해 줘”라고 할 때 설명 · 설명 \(reading.explanations)개")
                        : reading.isByHand ? tr("Reading · iPhone camera · \(reading.explanations) explained", "독서 중 · 아이폰으로 촬영 · 설명 \(reading.explanations)개")
                        : tr("Reading · \(photos) picture(s) every \(minutes) min · \(reading.explanations) explained",
                          "독서 중 · \(minutes)분마다 \(photos)장 · 설명 \(reading.explanations)개"))
                    .font(.hudMono(11, weight: .medium))
                    .foregroundStyle(Color.hudInk)
                Spacer()
                if showsChat, !viewModel.readingText.pages.isEmpty, viewModel.config.readingMode != .own {
                    bannerButton(tr("Text", "글 보기")) { showsChat = false }
                }
                bannerButton(tr("End", "끝내기")) { viewModel.toggleReading() }
                if playerOpen, viewModel.config.readingMode != .own { bannerButton(tr("Fold", "접기")) { playerOpen = false } }
            }
            // So large that it is seen from the book (user, 2027-01-01)
            if let sign = viewModel.talkSign ?? (viewModel.state == .listening ? .hearing : nil) {
                HStack(spacing: 10) {
                    Image(systemName: sign == .hearing ? "ear" : sign == .again || sign.isMissed ? "questionmark.bubble" : "ellipsis.bubble")
                        .font(.system(size: 20, weight: .semibold))
                    Text(tr(sign.english, sign.korean)).font(.system(size: 19, weight: .semibold)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .foregroundStyle(Color.hudViolet)
                .accessibilityElement(children: .combine)
            }
            if let place = viewModel.stack.place {
                Text(tr(place.english, place.korean)).font(.hudMono(11)).foregroundStyle(Color.hudInk).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let work = viewModel.readingWork {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(tr(work.english, work.korean)).font(.hudMono(11)).foregroundStyle(Color.hudMuted)
                    Spacer()
                }
            }
            if let waits = viewModel.readingWaits {
                Text(waits)
                    .font(.hudMono(11))
                    .foregroundStyle(Color.hudInk)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let share = viewModel.readingLegibility {
                Text(tr("Legible (estimate): \(share)", "인식률(추정) · \(share)"))
                    .font(.hudMono(11))
                    .foregroundStyle(Color.hudMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            let isOwn = viewModel.config.readingMode == .own
            if !isOwn, !playerOpen {
                SmallReadingPlayer(viewModel: viewModel, isByHand: reading.isByHand) { playerOpen = true }
            } else {
            if !isOwn { ReadingPlayer(viewModel: viewModel, showsText: !showsPage) }
            HStack(spacing: 6) {
                readingButton(reading.isByHand ? "camera" : "doc.text.viewfinder", reading.isByHand ? tr("Take picture", "촬영") : tr("Analyze page", "페이지 분석")) { viewModel.analyzePage() }
                    .disabled(viewModel.takesPictures)
                readingButton("lightbulb", tr("Explain", "설명 시작")) { viewModel.explainNow() }
                if isOwn { readingButton("arrow.counterclockwise", tr("Hear again", "다시 듣기")) { viewModel.readAgain() } }
            }
            if !isOwn {
                HStack(spacing: 6) {
                    readingButton("arrow.counterclockwise", tr("From the start", "처음부터 다시")) { viewModel.readAgain() }
                    // Several pages first, then read one after the other (user, 2027-01-01)
                    if viewModel.collects {
                        readingButton("checkmark", tr("That is all (\(viewModel.stack.waiting.count))", "다 찍었어요 (\(viewModel.stack.waiting.count)장)")) { viewModel.pagesCollected() }
                    } else {
                        readingButton("square.stack", tr("Photograph several pages", "여러 쪽 찍기")) { Task { await viewModel.collectPages() } }
                            .disabled(viewModel.takesPictures)
                    }
                }
            }
            }
        }
        .buttonStyle(.press)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .hudPanel(border: .hudViolet)
    }

    private func bannerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.hudViolet)
            .frame(minWidth: 48, minHeight: 36)
    }

    private func readingButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .labelStyle(.titleOnly)
                .font(.system(size: 15, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 40)
        }
        .buttonStyle(.pressBox(.hudViolet))
    }

    private func noticeBanner(_ text: String) -> some View {
        Text(text)
            .font(.hudMono(11, weight: .medium))
            .foregroundStyle(Color.hudInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .hudPanel(border: .hudLineStrong)
    }

    private func errorBanner(_ error: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.hudBad)
                .hudGlow(.hudBad, radius: 4)
            Text(error).font(.caption).foregroundStyle(Color.hudInk).lineLimit(3)
            Spacer()
            Button { viewModel.errorMessage = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.hudBad)
                    .frame(width: 22, height: 22)
                    .hudPanel(border: Color.hudBad.opacity(0.6))
            }
            .accessibilityLabel(tr("Dismiss message", "메시지 닫기"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .hudPanel(border: .hudBad, glow: Color.hudBad.opacity(0.35), accent: .hudBad, tint: .hudBad)
    }

    // MARK: - Input

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            // Pictures from the photo library go out with the next question (typed or spoken)
            Button { run(.photoFromLibrary) } label: { circleIcon("plus") }
                .accessibilityLabel(tr("Attach pictures", "사진 올리기"))
            if !viewModel.attachedPhotos.isEmpty {
                Button { viewModel.clearAttachedPhotos() } label: {
                    Text(viewModel.usesKorean ? "\(viewModel.attachedPhotos.count)장 ✕" : "\(viewModel.attachedPhotos.count) ✕")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.hudInk)
                        .padding(.horizontal, 10)
                        .frame(height: Self.inputButton)
                        .background(Color.hudBubble, in: Capsule())
                }
                .accessibilityLabel(tr("Remove attached pictures", "올린 사진 빼기"))
            }
            TextField(tr("Message", "메시지"), text: $textInput, prompt: Text(fieldPrompt).foregroundStyle(Color.hudMuted), axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .font(.body)
                .foregroundStyle(Color.hudInk)
                .tint(.hudSwitch)
                .focused($fieldFocused)
                .submitLabel(.send)
                .onSubmit(sendTextInput)
                .frame(minHeight: Self.inputButton)
                // Multi-line field: Return would only add a line break – send instead
                .onChange(of: textInput) { before, newValue in
                    guard newValue.contains(where: \.isNewline) else { return }
                    let lines = newValue.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    textInput = lines.joined(separator: " ")
                    // A pasted text with several lines stays in the field: it is sent when the user says so
                    if newValue.count == before.count + 1 { sendTextInput() }
                }
                .onChange(of: fieldFocused) { _, focused in
                    if !focused, textInput.isEmpty { askingDestination = false }
                }
            if textInput.isEmpty, viewModel.attachedPhotos.isEmpty {
                if !isBusy {
                    Button(action: micTapped) { waveButton(.own) }
                        .accessibilityLabel(viewModel.state == .disconnected ? tr("Connect", "연결") : tr("Speak a command", "말로 시키기"))
                }
                blackButton
            } else {
                Button(action: sendTextInput) { circleIcon("arrow.up", filled: true) }
                    .accessibilityLabel(tr("Send", "보내기"))
            }
        }
        .buttonStyle(.press)
        .padding(9)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.hudBackground)
                .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
        }
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline))
    }

    private static let inputButton: CGFloat = 38
    private static let waveSize: CGFloat = 23

    private var fieldPrompt: String {
        if askingDestination { return tr("Where to?", "어디로 안내할까요?") }
        switch viewModel.state {
        case .listening: return tr("Listening …", "듣고 있어요…")
        case .thinking: return tr("Thinking …", "생각하고 있어요…")
        case .speaking: return tr("Speaking …", "말하고 있어요…")
        default: return tr("Tell me what to do", "무엇을 할까요?")
        }
    }

    private var isBusy: Bool {
        switch viewModel.state {
        case .listening, .thinking, .speaking: return true
        default: return false
        }
    }

    /// C opens the spoken conversation in the Claude app (M beside it is this app, so the two are not mixed up); while this
    /// app is listening, thinking or speaking a black button stops that
    @ViewBuilder
    private var blackButton: some View {
        if isBusy {
            Button(action: micTapped) {
                circleIcon(viewModel.state == .thinking ? "mic" : "stop.fill", filled: true)
                    .overlay {
                        if viewModel.state == .listening { ListeningRing() }
                    }
            }
            .accessibilityLabel(busyLabel)
        } else if viewModel.config.talkInClaude {
            Button { run(.talk) } label: { waveButton(.claude) }
                .accessibilityLabel(tr("Talk with Claude", "클로드와 대화"))
                .accessibilityHint(tr("Opens the Claude app", "누르면 클로드 앱이 열려요"))
        }
    }

    private var busyLabel: String {
        switch viewModel.state {
        case .listening: return tr("Stop listening", "듣기 중지")
        case .speaking: return tr("Interrupt speech", "말하기 중단")
        default: return tr("Speak", "말하기")
        }
    }

    /// Both the same way, not filled: the user wants C as quiet as M, in light and dark
    private func waveButton(_ letter: WaveLetter) -> some View {
        letter.fill(Color.hudInk)
            .frame(width: Self.waveSize, height: Self.waveSize)
            .frame(width: Self.inputButton, height: Self.inputButton)
            .overlay(Circle().strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline))
            .contentShape(Circle())
    }

    private func circleIcon(_ name: String, filled: Bool = false) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(filled ? Color.hudBackground : Color.hudInk)
            .frame(width: Self.inputButton, height: Self.inputButton)
            .background(filled ? Color.hudCyan : Color.hudFill, in: Circle())
            .contentShape(Circle())
    }

    private func micTapped() {
        haptic()
        fieldFocused = false
        if viewModel.state == .speaking {
            viewModel.interruptSpeaking()
        } else if viewModel.canTalk {
            viewModel.toggleListening()
        } else {
            Task { await viewModel.connect() }
        }
    }

    private func sendTextInput() {
        let typed = textInput.trimmingCharacters(in: .whitespacesAndNewlines)
        // "대구역으로 가자" is a whole command already
        let isCommand = FreeCommand.of(typed, playlists: [], saved: [], now: Date(), calendar: .current) != nil
        let text = askingDestination && !typed.isEmpty && !isCommand ? tr("Take me to \(typed).", "\(typed)까지 길 안내해 줘.") : typed
        textInput = ""
        askingDestination = false
        fieldFocused = false
        haptic()
        send(text)
    }

    private func attach(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        isAttaching = true
        Task {
            defer { isAttaching = false }
            var photos: [Data] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self), let jpeg = PhotoLibrary.jpeg(data) {
                    photos.append(jpeg)
                }
            }
            if photos.count < items.count {
                viewModel.notice = tr("\(items.count - photos.count) picture(s) could not be loaded. Pictures kept in iCloud need an internet connection.", "사진 \(items.count - photos.count)장을 불러오지 못했어요. iCloud에 있는 사진은 인터넷이 연결돼 있어야 해요.")
            }
            if !photos.isEmpty { viewModel.attachPhotos(photos) }
            pickedPhotos = []
        }
    }

    private func haptic() {
        Haptics.tap()
    }
}

/// Ring around the black button while the microphone is open (stands still with "Reduce Motion")
private struct ListeningRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grown = false

    var body: some View {
        Circle()
            .stroke(Color.hudBad, lineWidth: 2)
            .scaleEffect(grown ? 1.3 : 1.05)
            .opacity(grown ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) { grown = true }
            }
    }
}

// MARK: - Approval card (permission relay)

struct PermissionCard: View {
    let request: PermissionRequest
    let answer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(tr("Claude wants to run \(request.toolName)", "Claude가 \(request.toolName) 실행을 요청해요"), systemImage: "lock.shield.fill")
                .font(.hudDisplay(13))
                .foregroundStyle(Color.hudInk)
            if !request.description.isEmpty {
                Text(request.description).font(.caption).foregroundStyle(Color.hudInk)
            }
            if !request.inputPreview.isEmpty {
                Text(request.inputPreview)
                    .font(.hudMono(11, weight: .regular))
                    .foregroundStyle(Color.hudInk)
                    .lineLimit(4)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.hudBackground.opacity(0.7), in: RoundedRectangle(cornerRadius: HUDMetrics.radius))
                    .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius).strokeBorder(Color.hudLine, lineWidth: HUDMetrics.hairline))
            }
            HStack {
                Button(role: .destructive) { answer(false) } label: {
                    Label(tr("Deny", "거부"), systemImage: "xmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(HUDButtonStyle(color: .hudBad))
                Button { answer(true) } label: {
                    Label(tr("Allow", "허용"), systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
            Text(tr("Or just say \"Yes\" or \"No\".", "“네” 또는 “아니요”라고 말해도 돼요.")).font(.hudMono(10)).foregroundStyle(Color.hudMuted)
        }
        .padding(14)
        .hudPanel(border: .hudLineStrong, glow: .hudGlow)
    }
}

// MARK: - iPhone camera preview

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession
    var shows = AVLayerVideoGravity.resizeAspectFill

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = shows
        return view
    }

    func updateUIView(_ uiView: PreviewContainerView, context: Context) {}

    final class PreviewContainerView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // layerClass is set to AVCaptureVideoPreviewLayer above
            layer as! AVCaptureVideoPreviewLayer // swiftlint:disable:this force_cast
        }
    }
}

// MARK: - Glasses preview

/// Small picture of what the glasses see. Separate subview so that only it is redrawn on every video frame;
/// nothing is shown while the camera is off.
struct GlassesPreview: View {
    @ObservedObject var rayBanManager: RayBanManager

    var body: some View {
        if rayBanManager.latestImage != nil {
            RayBanVideoView(rayBanManager: rayBanManager).cameraCard()
        }
    }
}

extension View {
    func cameraCard() -> some View {
        frame(width: 120, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous).strokeBorder(Color.hudLine, lineWidth: HUDMetrics.hairline))
            .accessibilityLabel(tr("Camera image", "카메라 영상"))
    }
}

struct BatteryBadge: View {
    @ObservedObject var rayBanManager: RayBanManager

    var body: some View {
        if let battery = rayBanManager.batteryLevel {
            // The number alone was taken for something else (user, 2026-12-31)
            HStack(spacing: 3) {
                Image(systemName: "eyeglasses").font(.system(size: 12))
                Text("\(battery)%").font(.hudMono(11, weight: .medium))
            }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .foregroundStyle(battery < 15 ? Color.hudBad : Color.hudInk)
                .accessibilityLabel(tr("Glasses battery \(battery) percent", "안경 배터리 \(battery)퍼센트"))
        }
    }
}

struct RayBanVideoView: UIViewRepresentable {
    @ObservedObject var rayBanManager: RayBanManager

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.backgroundColor = UIColor(Color.hudBackground)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }

    /// Called on every new frame (this used to run on a display link,
    /// which created a task per screen frame).
    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.image = rayBanManager.latestImage
    }
}


// MARK: - Running timers

struct TimersBar: View {
    let timers: [RunningTimer]
    let onCancel: (RunningTimer) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(timers) { timer in
                    Button { onCancel(timer) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: timer.isAlarm ? "alarm.fill" : "timer")
                            Text(timer.label).lineLimit(1)
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                Text(Self.remaining(until: timer.fireDate, now: context.date, isAlarm: timer.isAlarm))
                                    .monospacedDigit()
                            }
                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).opacity(0.6)
                        }
                        .font(.hudMono(12, weight: .semibold))
                        .foregroundStyle(Color.hudGold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .hudPanel(border: Color.hudGold.opacity(0.7), glow: Color.hudGold.opacity(0.25), tint: .hudGold)
                    }
                    .buttonStyle(.press)
                    .accessibilityLabel((timer.isAlarm ? tr("Alarm", "알람") : tr("Timer", "타이머")) + " \(timer.label), " + tr("tap to delete", "탭하면 삭제"))
                }
            }
            .padding(.horizontal, 16)
        }
    }

    static func remaining(until date: Date, now: Date, isAlarm: Bool) -> String {
        if isAlarm {
            return date.formatted(date: .omitted, time: .shortened)
        }
        let seconds = max(0, Int(date.timeIntervalSince(now)))
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

// MARK: - Confirmation before call, message, navigation

struct ActionConfirmationCard: View {
    let confirmation: ActionConfirmation
    let onSelect: (ActionConfirmation.Option) -> Void
    let onCancel: () -> Void

    private var icon: String {
        switch confirmation.kind {
        case .call: return "phone.fill"
        case .message: return "message.fill"
        case .navigate: return "map.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(confirmation.title, systemImage: icon)
                .font(.hudDisplay(14))
                .foregroundStyle(Color.hudInk)
            if case .message(let text) = confirmation.kind {
                Text("“\(text)”").font(.caption).foregroundStyle(Color.hudInk).lineLimit(3)
            }
            ForEach(confirmation.options) { option in
                Button { onSelect(option) } label: {
                    Label(option.label, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(HUDButtonStyle(filled: true))
            }
            Button(role: .cancel, action: onCancel) {
                Text(tr("Cancel", "취소")).frame(maxWidth: .infinity)
            }
            .buttonStyle(HUDButtonStyle(color: .hudMuted))
            if confirmation.options.count == 1 {
                Text(tr("Or just say \"Yes\" or \"No\".", "“네” 또는 “아니요”라고 말해도 돼요.")).font(.hudMono(10)).foregroundStyle(Color.hudMuted)
            }
        }
        .padding(14)
        .hudPanel(border: .hudLineStrong, glow: .hudGlow)
    }
}

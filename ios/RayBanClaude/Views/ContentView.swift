import SwiftUI
import AVFoundation
import PhotosUI

struct ContentView: View {
    @ObservedObject var viewModel: SessionViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var textInput = ""
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var hasRequestedPermissions = false
    @State private var showQuickActions = false
    private let appearanceClock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        layeredContent
            .sheet(item: messageDraftBinding) { draft in
                MessageComposeView(draft: draft) { viewModel.phoneActions.messageDraft = nil }
                    .ignoresSafeArea()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView(viewModel: viewModel, costTracker: viewModel.costTracker, rayBanManager: viewModel.rayBanManager, modeManager: viewModel.modeManager)
            }
            .alert(tr("Pair with PC?", "PC와 연결할까요?"), isPresented: pairingBinding) {
                Button(tr("Pair", "연결")) { viewModel.confirmPairing() }
                Button(tr("Cancel", "취소"), role: .cancel) { viewModel.pendingPairing = nil }
            } message: {
                Text(pairingMessage)
            }
            .onChange(of: viewModel.modeManager.activeMode.id) { _, _ in showQuickActionsTemporarily() }
            .onChange(of: viewModel.notice) { _, notice in hideNoticeLater(notice) }
            .onAppear {
                // Default: the iPhone may lock – the app keeps listening through the glasses (pocket mode)
                UIApplication.shared.isIdleTimerDisabled = viewModel.config.keepScreenOn
                AppearanceController.apply(viewModel.config)
                if DemoMode.showSettings { showSettings = true }
            }
            .onChange(of: viewModel.config.keepScreenOn) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .onChange(of: scenePhase) { _, phase in
                viewModel.scenePhaseChanged(phase)
                if phase == .active { AppearanceController.apply(viewModel.config) }
            }
            // Light or dark: at once when the setting changes, and every half minute for "by time of day"
            .onChange(of: viewModel.config.appearanceMode) { _, _ in AppearanceController.apply(viewModel.config) }
            .onChange(of: viewModel.config.lightFromMinutes) { _, _ in AppearanceController.apply(viewModel.config) }
            .onChange(of: viewModel.config.darkFromMinutes) { _, _ in AppearanceController.apply(viewModel.config) }
            .onReceive(appearanceClock) { _ in AppearanceController.apply(viewModel.config) }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .task { await requestPermissionsAndConnect() }
    }

    // MARK: - Layout

    private var layeredContent: some View {
        ZStack {
            cameraLayer.ignoresSafeArea()
            gradients
            mainColumn
        }
        .animation(.easeInOut(duration: 0.25), value: viewModel.transcript.count)
        .animation(.easeInOut(duration: 0.2), value: viewModel.state)
        .animation(.easeInOut(duration: 0.2), value: viewModel.errorMessage)
        .animation(.easeInOut(duration: 0.2), value: viewModel.pendingPermission)
    }

    private var gradients: some View {
        ZStack {
            VStack {
                Spacer()
                LinearGradient(colors: [.clear, Color.hudBackground.opacity(0.65), Color.hudBackground.opacity(0.9)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 460)
            }
            VStack {
                LinearGradient(colors: [Color.hudBackground.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 140)
                Spacer()
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            headerSection
            Spacer()
            cardsSection
            textInputBar.padding(.horizontal, 16).padding(.top, 10)
            bottomControls.padding(.vertical, 8)
        }
    }

    private var headerSection: some View {
        VStack(spacing: 0) {
            topBar.padding(.horizontal, 16).padding(.top, 4)
            if viewModel.config.talkInClaude {
                talkButton.padding(.horizontal, 16).padding(.top, 6)
            } else {
                modeSelector.padding(.top, 6)
            }
            listeningPlaceButton.padding(.horizontal, 16).padding(.top, 6)
            if !viewModel.phoneActions.timers.isEmpty {
                TimersBar(timers: viewModel.phoneActions.timers) { viewModel.phoneActions.cancel($0) }
                    .padding(.top, 6)
            }
            if showQuickActions, !viewModel.config.talkInClaude {
                quickActionBar.padding(.top, 6).transition(.opacity)
            }
            if !viewModel.canTalk && !viewModel.config.isConfigured && !viewModel.config.hasDirectKey {
                pairingHint.padding(.horizontal, 16).padding(.top, 12)
            }
        }
    }

    private var cardsSection: some View {
        VStack(spacing: 0) {
            if !viewModel.transcript.isEmpty {
                TranscriptView(messages: viewModel.transcript, fileRequest: viewModel.bridge.fileRequest)
                    .frame(maxHeight: 300)
                    .padding(.horizontal, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !viewModel.currentTranscription.isEmpty {
                liveTranscriptionBanner.padding(.horizontal, 16).padding(.top, 8)
            }
            promptCards
            bannerStack
        }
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
        return tr("Meta Adventurer Claude will connect to \(host):\(port). Only confirm if you just scanned the QR code in your own dashboard.", "Meta Adventurer Claude가 \(host):\(port)에 연결해요. 본인 대시보드의 QR 코드를 방금 스캔한 경우에만 확인하세요.")
    }

    private func hideNoticeLater(_ notice: String?) {
        guard notice != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            if viewModel.notice == notice { viewModel.notice = nil }
        }
    }

    private func requestPermissionsAndConnect() async {
        guard !hasRequestedPermissions, !DemoMode.isActive else { return }
        hasRequestedPermissions = true
        if await viewModel.speechManager.requestAuthorization() {
            await viewModel.connect()
            // Once, on the screen – afterwards the calendar works by voice with the iPhone locked
            if AppFeatures.offers(tool: "calendar") { await viewModel.phoneActions.calendar.askForAccessIfNeeded() }
        } else {
            viewModel.errorMessage = tr("Microphone/speech recognition not allowed – enable it in iOS Settings", "마이크·음성 인식이 허용되지 않았어요 – iOS 설정에서 허용해 주세요")
        }
    }

    // MARK: - Camera

    @ViewBuilder
    private var cameraLayer: some View {
        if DemoMode.isActive {
            DemoSceneView()
        } else if viewModel.activeFrameSource == .iPhone {
            CameraPreviewView(session: viewModel.cameraManager.captureSession)
        } else {
            RayBanLayer(
                rayBanManager: viewModel.rayBanManager,
                status: viewModel.frameSourceStatus,
                isConnected: viewModel.canTalk
            )
        }
    }

    // MARK: - Modes

    private var modeSelector: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.modeManager.visibleModes) { mode in
                        modePill(mode).id(mode.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            .onChange(of: viewModel.modeManager.activeMode.id) { _, newId in
                withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(newId, anchor: .center) }
            }
            .onAppear { proxy.scrollTo(viewModel.modeManager.activeMode.id, anchor: .center) }
        }
    }

    private func modePill(_ mode: VisionMode) -> some View {
        let isActive = viewModel.modeManager.activeMode.id == mode.id
        return Button {
            haptic(.light)
            viewModel.modeManager.setActiveMode(mode)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? Color.hudInk : mode.swiftColor)
                Text(mode.title(korean: viewModel.usesKorean))
                    .font(.hudMono(11, weight: .semibold))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(isActive ? Color.hudInk : Color.hudMuted)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isActive ? mode.swiftColor.opacity(0.3) : Color.hudPanel,
                        in: RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous)
                .strokeBorder(isActive ? mode.swiftColor : Color.hudLine, lineWidth: HUDMetrics.hairline))
            .shadow(color: isActive ? mode.swiftColor.opacity(0.6) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tr("Mode ", "모드 ") + mode.title(korean: viewModel.usesKorean) + (isActive ? tr(", active", ", 사용 중") : ""))
    }

    /// Conversations take place in the Claude app: one tap goes there
    private var talkButton: some View {
        HStack {
            Button {
                haptic(.medium)
                viewModel.talkWithClaude()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.hudCyan)
                    Text(tr("Talk with Claude", "클로드와 대화"))
                        .font(.hudMono(12, weight: .semibold))
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.hudMuted)
                }
                .foregroundStyle(Color.hudInk)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .hudPanel(border: .hudLineStrong)
            }
            .buttonStyle(.plain)
            .accessibilityHint(tr("Opens the Claude app", "누르면 클로드 앱이 열려요"))
            Spacer(minLength: 0)
        }
    }

    /// Car or glasses: one tap moves the sound, also in the middle of an answer
    private var listeningPlaceButton: some View {
        let onGlasses = viewModel.listeningPlace == .glasses
        return HStack {
            Button {
                haptic(.medium)
                viewModel.toggleListeningPlace()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: onGlasses ? "eyeglasses" : "car.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.hudCyan)
                    Text(onGlasses ? tr("In the car: glasses", "차에서: 안경으로 듣기") : tr("In the car: car", "차에서: 차로 듣기"))
                        .font(.hudMono(12, weight: .semibold))
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.hudMuted)
                }
                .foregroundStyle(Color.hudInk)
                .padding(.horizontal, 12)
                .frame(minHeight: 40)
                .hudPanel(border: onGlasses ? .hudCyan : .hudLineStrong)
            }
            .buttonStyle(.plain)
            .accessibilityHint(onGlasses ? tr("Switches to the car", "누르면 차로 바꿔요") : tr("Switches to the glasses", "누르면 안경으로 바꿔요"))
            Spacer(minLength: 0)
        }
    }

    private var quickActionBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(viewModel.modeManager.activeMode.actions(korean: viewModel.usesKorean), id: \.self) { action in
                    Button {
                        haptic(.light)
                        Task { await viewModel.sendText(action) }
                    } label: {
                        let color = viewModel.modeManager.activeMode.swiftColor
                        Text(action)
                            .font(.hudMono(11, weight: .medium))
                            .foregroundStyle(Color.hudInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .hudPanel(border: color.opacity(0.6), tint: color)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func showQuickActionsTemporarily() {
        withAnimation { showQuickActions = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            withAnimation(.easeOut(duration: 0.5)) { showQuickActions = false }
        }
    }

    // MARK: - Status bar

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(routeColor)
                    .frame(width: 7, height: 7)
                    .shadow(color: routeColor, radius: 4)
                Image(systemName: routeIcon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.hudCyan)
                Text(routeLabel)
                    .font(.hudMono(11, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: viewModel.activeFrameSource.icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(frameSourceColor)
                if viewModel.activeFrameSource == .rayBan {
                    BatteryBadge(rayBanManager: viewModel.rayBanManager)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .hudPanel(border: .hudLineStrong)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(routeAccessibility)

            HStack(spacing: 6) {
                stateIcon
                    .font(.system(size: 11, weight: .medium))
                    .hudGlow(stateColor, radius: 4)
                Text(viewModel.config.powerSave ? tr("Power save", "절전 중") : (viewModel.musicYield ? tr("Music – resting", "음악 재생 중 · 쉬는 중") : viewModel.state.label))
                    .font(.hudMono(11, weight: .semibold))
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(stateColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .hudPanel(border: stateColor.opacity(0.5))

            Spacer(minLength: 0)

            Button {
                haptic(.light)
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.hudCyan)
                    .hudGlow(radius: 4)
                    .frame(width: 36, height: 36)
                    .hudPanel(border: .hudLineStrong)
            }
            .accessibilityLabel(tr("Settings", "설정"))
        }
        .foregroundStyle(Color.hudInk)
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
                    .textCase(.uppercase)
                    .foregroundStyle(Color.hudInk)
                Text("설정 → Claude API에 Anthropic API 키(sk-ant-로 시작)를 넣으면 바로 쓸 수 있어요.")
                    .font(.caption)
                    .foregroundStyle(Color.hudMuted)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hudPanel(border: .hudLineStrong, glow: .hudGlow, accent: .hudCyan)
    }

    // MARK: - Banner

    private var liveTranscriptionBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .foregroundStyle(Color.hudCyan)
                .hudGlow(radius: 4)
                .symbolEffect(.variableColor.iterative, isActive: true)
            Text(viewModel.currentTranscription)
                .font(.subheadline)
                .foregroundStyle(Color.hudInk)
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hudPanel(border: .hudLineStrong, accent: .hudCyan)
    }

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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .hudPanel(border: Color.hudOK.opacity(0.5), accent: .hudOK)
    }

    private var meetingBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "waveform.badge.mic").foregroundStyle(Color.hudGold)
                Text(viewModel.usesKorean
                     ? "회의듣기 중 · 받아쓴 말 \(viewModel.meetingHeardCount)개"
                     : "Meeting briefing · \(viewModel.meetingHeardCount) pieces heard")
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
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .hudPanel(border: .hudGold)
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

    private var textInputBar: some View {
        HStack(spacing: 8) {
            // Pictures from the photo library go out with the next question (typed or spoken)
            PhotosPicker(selection: $pickedPhotos, maxSelectionCount: SessionViewModel.maxAttachedPhotos, matching: .images) {
                Image(systemName: viewModel.attachedPhotos.isEmpty ? "photo.on.rectangle" : "photo.fill.on.rectangle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.hudCyan)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel(tr("Attach pictures", "사진 올리기"))
            .onChange(of: pickedPhotos) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    var photos: [Data] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self), let jpeg = PhotoLibrary.jpeg(data) {
                            photos.append(jpeg)
                        }
                    }
                    viewModel.attachPhotos(photos)
                    pickedPhotos = []
                }
            }
            if !viewModel.attachedPhotos.isEmpty {
                Button {
                    viewModel.clearAttachedPhotos()
                } label: {
                    Text(viewModel.usesKorean ? "\(viewModel.attachedPhotos.count)장 ✕" : "\(viewModel.attachedPhotos.count) ✕")
                        .font(.hudMono(11, weight: .medium))
                        .foregroundStyle(Color.hudInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.hudLine, in: Capsule())
                }
                .accessibilityLabel(tr("Remove attached pictures", "올린 사진 빼기"))
            }
            TextField(tr("Message", "메시지"), text: $textInput,
                      prompt: Text(tr("Message …", "메시지 입력…")).foregroundStyle(Color.hudMuted), axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .foregroundStyle(Color.hudInk)
                .tint(.hudCyan)
                .submitLabel(.send)
                .onSubmit(sendTextInput)
                // Multi-line field: Return would only add a line break – send instead
                .onChange(of: textInput) { _, newValue in
                    guard newValue.contains("\n") else { return }
                    textInput = newValue.replacingOccurrences(of: "\n", with: "")
                    sendTextInput()
                }
            if !textInput.isEmpty || !viewModel.attachedPhotos.isEmpty {
                Button(action: sendTextInput) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.hudBackground)
                        .frame(width: 30, height: 30)
                        .background(Color.hudCyan, in: RoundedRectangle(cornerRadius: HUDMetrics.radius))
                        .hudGlow()
                }
                .accessibilityLabel(tr("Send", "보내기"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .hudPanel(border: .hudLineStrong)
    }

    private func sendTextInput() {
        let text = textInput
        textInput = ""
        haptic(.light)
        Task { await viewModel.sendText(text) }
    }

    private var bottomControls: some View {
        HStack(spacing: 0) {
            Button {
                haptic(.medium)
                viewModel.resetConversation()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.counterclockwise").font(.system(size: 18, weight: .medium))
                    Text(tr("New", "새 대화")).font(.hudMono(10, weight: .semibold)).textCase(.uppercase).tracking(1)
                }
                .foregroundStyle(Color.hudMuted)
                .frame(maxWidth: .infinity)
            }
            .accessibilityLabel(tr("Reset conversation", "대화 새로 시작"))

            micButton

            Button {
                haptic(.light)
                viewModel.activeFrameSource = viewModel.activeFrameSource == .iPhone ? .rayBan : .iPhone
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: viewModel.activeFrameSource.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(frameSourceColor)
                        .hudGlow(frameSourceColor, radius: 4)
                    Text(viewModel.activeFrameSource.shortLabel)
                        .font(.hudMono(10, weight: .semibold))
                        .textCase(.uppercase)
                        .tracking(1)
                        .foregroundStyle(Color.hudMuted)
                }
                .frame(maxWidth: .infinity)
            }
            .accessibilityLabel(tr("Switch camera, currently ", "카메라 전환, 현재 ") + viewModel.activeFrameSource.title)
        }
        .padding(.horizontal, 24)
        // Room for the reactor rings around the microphone button
        .padding(.vertical, 18)
        .hudPanel(border: .hudLineStrong)
        .padding(.horizontal, 12)
    }

    /// Microphone button; in standby ("Say 'Hey Claude'") reactor rings rotate around it
    private var micButton: some View {
        Button {
            haptic(viewModel.state == .speaking ? .rigid : .medium)
            if viewModel.state == .speaking {
                viewModel.interruptSpeaking()
            } else if viewModel.canTalk {
                viewModel.toggleListening()
            } else {
                Task { await viewModel.connect() }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [micButtonColor, micButtonColor.opacity(0.55)],
                                         center: .center, startRadius: 6, endRadius: 40))
                    .overlay(Circle().strokeBorder(micButtonColor, lineWidth: 1.5))
                    .shadow(color: micButtonColor.opacity(micIsDimmed ? 0 : 0.6), radius: 16)
                if viewModel.isProcessing && viewModel.state == .thinking {
                    ProgressView().tint(micIconColor)
                } else {
                    Image(systemName: micButtonIcon)
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(micIconColor)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: 72, height: 72)
            .background { micHalo }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .accessibilityLabel(micAccessibilityLabel)
    }

    @ViewBuilder
    private var micHalo: some View {
        switch viewModel.state {
        case .standby:
            ReactorRings(diameter: 112).transition(.opacity)
        case .listening:
            ListeningPulse(color: .hudBad)
        default:
            Circle()
                .strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline)
                .frame(width: 88, height: 88)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private var stateIcon: some View {
        switch viewModel.state {
        case .disconnected: Image(systemName: "wifi.slash")
        case .idle: Image(systemName: "checkmark")
        case .standby: Image(systemName: "ear")
        case .listening: Image(systemName: "waveform")
        case .thinking: Image(systemName: "brain")
        case .speaking: Image(systemName: "speaker.wave.2.fill")
        }
    }

    private var stateColor: Color {
        switch viewModel.state {
        case .disconnected: return .hudBad
        case .idle: return .hudOK
        case .standby: return .hudCyan
        case .listening: return .hudBad
        case .thinking: return .hudWarn
        case .speaking: return .hudCyan
        }
    }

    /// Without a connection the button is dimmed (tapping reconnects)
    private var micIsDimmed: Bool {
        switch viewModel.state {
        case .listening, .thinking, .speaking: return false
        default: return !viewModel.canTalk
        }
    }

    private var micButtonColor: Color {
        switch viewModel.state {
        case .listening: return .hudBad
        case .thinking: return .hudGold
        case .speaking: return .hudCyan
        default: return micIsDimmed ? .hudLineStrong : .hudCyan
        }
    }

    /// Night-blue icon on a glowing button, light one on a dimmed button
    private var micIconColor: Color {
        micIsDimmed ? .hudInk : .hudBackground
    }

    private var micButtonIcon: String {
        switch viewModel.state {
        case .listening: return "mic.fill"
        case .thinking: return "ellipsis"
        case .speaking: return "stop.fill"
        case .disconnected: return "wifi.slash"
        case .idle, .standby: return "mic"
        }
    }

    private var micAccessibilityLabel: String {
        switch viewModel.state {
        case .listening: return tr("Stop listening", "듣기 중지")
        case .speaking: return tr("Interrupt speech", "말하기 중단")
        case .disconnected: return tr("Connect", "연결")
        case .standby: return tr("Speak – or just say \"Hey Claude\"", "말하기 – 또는 “AI 클로드”라고 부르세요")
        default: return tr("Speak", "말하기")
        }
    }

    private var routeColor: Color {
        switch viewModel.route {
        case .pc: return .hudOK
        case .direct: return .hudWarn
        case .none: return .hudBad
        }
    }

    private var routeIcon: String {
        switch viewModel.route {
        case .pc: return "desktopcomputer"
        case .direct: return "antenna.radiowaves.left.and.right"
        case .none: return "wifi.slash"
        }
    }

    private var routeLabel: String {
        switch viewModel.route {
        case .pc: return viewModel.viaTailscale ? tr("PC · away", "PC · 외부") : "PC"
        case .direct: return tr("Direct", "직접 연결")
        case .none: return tr("Offline", "오프라인")
        }
    }

    private var routeAccessibility: String {
        switch viewModel.route {
        case .pc: return viewModel.viaTailscale ? tr("Connected to the PC via Tailscale while away", "외부에서 Tailscale로 PC에 연결됨") : tr("Connected to the PC", "PC에 연결됨")
        case .direct: return tr("No PC, connected directly to Claude", "PC 없이 Claude에 직접 연결됨")
        case .none: return tr("Not connected", "연결 안 됨")
        }
    }

    private var frameSourceColor: Color {
        switch viewModel.frameSourceStatus {
        case .connected: return .hudOK
        case .standby: return .hudOK.opacity(0.7)
        case .connecting: return .hudWarn
        case .error: return .hudBad
        case .disconnected: return .hudMuted
        }
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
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
                .textCase(.uppercase)
                .foregroundStyle(Color.hudGold)
                .hudGlow(.hudGold, radius: 4)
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
                .buttonStyle(HUDButtonStyle(color: .hudOK, filled: true))
            }
            Text(tr("Or just say \"Yes\" or \"No\".", "“네” 또는 “아니요”라고 말해도 돼요.")).font(.hudMono(10)).foregroundStyle(Color.hudMuted)
        }
        .padding(14)
        .hudPanel(border: Color.hudGold.opacity(0.7), glow: Color.hudGold.opacity(0.3), accent: .hudGold, tint: .hudGold)
    }
}

// MARK: - Microphone is listening

/// Pulsing ring while the microphone is open (stands still with "Reduce Motion")
struct ListeningPulse: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    var body: some View {
        Circle()
            .stroke(color.opacity(0.5), lineWidth: 3)
            .frame(width: 84, height: 84)
            .scaleEffect(pulse ? 1.25 : 1.0)
            .opacity(pulse ? 0 : 1)
            .shadow(color: color, radius: 6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                pulse = false
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) { pulse = true }
            }
    }
}

// MARK: - iPhone camera preview

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewContainerView {
        let view = PreviewContainerView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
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

/// Separate subview so that only it is redrawn on every video frame.
struct RayBanLayer: View {
    @ObservedObject var rayBanManager: RayBanManager
    let status: FrameSourceStatus
    let isConnected: Bool

    var body: some View {
        ZStack {
            RayBanVideoView(rayBanManager: rayBanManager)
            if rayBanManager.latestImage == nil {
                HUDBackdrop()
                VStack(spacing: 18) {
                    lens
                    if status == .standby && isConnected {
                        HUDLabel(tr("Camera off", "카메라 꺼짐"))
                        Text(tr("The glasses only take a photo on demand – when you show or ask something (\"What is that?\").", "안경은 필요할 때만 사진을 찍어요 – 무언가를 보여 주거나 물어볼 때요(“이게 뭐야?”)."))
                            .font(.subheadline)
                            .foregroundStyle(Color.hudMuted)
                            .multilineTextAlignment(.center)
                    } else if status.isConnected {
                        ProgressView().tint(.hudCyan)
                        HUDLabel(tr("Receiving image from the glasses …", "안경에서 영상을 받는 중…"))
                    } else {
                        Text(isConnected ? status.label : tr("Connect to the PC first", "먼저 연결해 주세요"))
                            .font(.hudMono(13))
                            .foregroundStyle(Color.hudMuted)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 32)
                .padding(.horizontal, 32)
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Glasses icon inside a stationary lens made of hairlines
    private var lens: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.hudGlow, .clear], center: .center, startRadius: 0, endRadius: 64))
            Circle()
                .strokeBorder(Color.hudLineStrong, lineWidth: HUDMetrics.hairline)
            Circle()
                .stroke(Color.hudRing, style: StrokeStyle(lineWidth: HUDMetrics.hairline, dash: [3, 4]))
                .padding(10)
            Image(systemName: "eyeglasses")
                .font(.system(size: 46, weight: .thin))
                .foregroundStyle(Color.hudCyan)
                .hudGlow(radius: 10)
        }
        .frame(width: 128, height: 128)
        .accessibilityHidden(true)
    }
}

struct BatteryBadge: View {
    @ObservedObject var rayBanManager: RayBanManager

    var body: some View {
        if let battery = rayBanManager.batteryLevel {
            Text("\(battery) %")
                .font(.hudMono(11, weight: .medium))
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
                        .textCase(.uppercase)
                        .foregroundStyle(Color.hudGold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .hudPanel(border: Color.hudGold.opacity(0.7), glow: Color.hudGold.opacity(0.25), tint: .hudGold)
                    }
                    .buttonStyle(.plain)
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
                .textCase(.uppercase)
                .foregroundStyle(Color.hudOK)
                .hudGlow(.hudOK, radius: 4)
            if case .message(let text) = confirmation.kind {
                Text("“\(text)”").font(.caption).foregroundStyle(Color.hudInk).lineLimit(3)
            }
            ForEach(confirmation.options) { option in
                Button { onSelect(option) } label: {
                    Label(option.label, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(HUDButtonStyle(color: .hudOK, filled: true))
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
        .hudPanel(border: Color.hudOK.opacity(0.7), glow: Color.hudOK.opacity(0.25), accent: .hudOK, tint: .hudOK)
    }
}

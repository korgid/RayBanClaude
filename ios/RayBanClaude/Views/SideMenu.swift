import SwiftUI

/// Pages that open over the main screen
enum AppPage: String, Identifiable {
    case settings, meetings, places, playlists, readings

    var id: String { rawValue }
}

/// What a tap on one of the app's functions starts
enum FunctionTap {
    case route(PlacePlanner.Kind)
    case routeElsewhere
    case routeToEvent
    case meeting
    /// Live translation: speech in another language into Korean, nothing else
    case interpret
    /// Start the live translation for this language
    case interpretFrom(InterpretLanguage)
    case photoWithGlasses
    case photoFromLibrary
    /// Start or end the reading aide
    case reading
    case read(ReadingStyle)
    /// Several pages are photographed first
    case collectPages
    /// Stories for a walk of so many minutes
    case walk(Int)
    case endWalk
    case listeningPlace
    /// A registered YouTube playlist by its name
    case playlist(String, shuffle: Bool)
    case talk
    case open(AppPage)
    case newConversation
}

/// The menu on the left, built like the Claude app's: name on top, the functions as a list with colored icons,
/// settings and "new" at the bottom.
struct SideMenu: View {
    @ObservedObject var viewModel: SessionViewModel
    @ObservedObject private var playlists = YouTubePlaylists.shared
    let onTap: (FunctionTap) -> Void

    @State private var openGroups: Set<FunctionGroup> = DemoMode.showOtherGroups ? [.photo, .reading, .youTube] : [.route]
    @State private var functionsShown = true

    private enum FunctionGroup { case route, meeting, interpret, photo, reading, walk, youTube }

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: "민자")
                .font(.system(size: 28, weight: .bold, design: .serif))
                .foregroundStyle(Color.hudInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .frame(height: 48)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    sectionHeader
                    if functionsShown { functions }
                }
                .padding(.bottom, 12)
            }
            Rectangle().fill(Color.hudLineStrong).frame(height: 0.5)
            bottomBar
        }
        // The shadow belongs to the sheet alone: on the whole menu SwiftUI draws it around every letter, which looks blurred
        .background {
            Color.hudBackground
                .shadow(color: .black.opacity(0.18), radius: 6)
                .ignoresSafeArea()
        }
    }

    private var sectionHeader: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { functionsShown.toggle() }
        } label: {
            HStack {
                Text(tr("Functions", "기능")).font(.subheadline.weight(.semibold)).foregroundStyle(Color.hudMuted)
                Spacer()
                chevron(functionsShown ? "chevron.up" : "chevron.down")
            }
            .padding(.horizontal, 24)
            .frame(minHeight: HUDMetrics.button)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    @ViewBuilder
    private var functions: some View {
        group(.route, icon: "location", color: .hudRose, title: tr("Directions", "길 안내")) {
            child("house", tr("Home", "집으로")) { onTap(.route(.home)) }
            child("building.2", tr("Work", "회사로")) { onTap(.route(.work)) }
            child("calendar", tr("Next appointment", "다음 일정 장소로")) { onTap(.routeToEvent) }
            child("magnifyingglass", tr("Somewhere else", "다른 곳으로")) { onTap(.routeElsewhere) }
            child("pencil", tr("Home and work address", "집·회사 주소")) { onTap(.open(.places)) }
        }
        if AppFeatures.meetingListening {
            group(.meeting, icon: "waveform.badge.mic", color: .hudGold, title: tr("Meeting listening", "회의듣기")) {
                child(viewModel.meetingActive && !viewModel.interpretingOnly ? "stop.circle" : "play.circle",
                      viewModel.meetingActive && !viewModel.interpretingOnly ? tr("End", "끝내기") : tr("Start", "시작")) { onTap(.meeting) }
                child("doc.text", tr("Records", "회의 기록")) { onTap(.open(.meetings)) }
            }
            group(.interpret, icon: "globe", color: .hudGold, title: tr("Live translation", "실시간 번역")) {
                if viewModel.interpretingOnly {
                    child("stop.circle", tr("End", "끝내기")) { onTap(.interpret) }
                } else {
                    // The language is chosen at the start: the recognition is set for it
                    ForEach(InterpretLanguage.allCases, id: \.self) { language in
                        child("play.circle", tr(language.english, language.korean)) { onTap(.interpretFrom(language)) }
                    }
                }
                child("doc.text", tr("Records", "번역 기록")) { onTap(.open(.meetings)) }
            }
        }
        group(.photo, icon: "camera", color: .hudViolet, title: tr("Photos", "사진 분석")) {
            child("eyeglasses", tr("Take one and explain it", "찍어서 설명 듣기")) { onTap(.photoWithGlasses) }
            child("photo.on.rectangle", tr("Choose from the library", "사진첩에서 고르기")) { onTap(.photoFromLibrary) }
        }
        group(.reading, icon: "book", color: .hudViolet, title: tr("Reading aide", "독서")) {
            if viewModel.reading != nil { child("stop.circle", tr("End reading", "독서 끝내기")) { onTap(.reading) } }
            ForEach(ReadingStyle.allCases) { style in
                child(viewModel.config.readingStyle == style ? "checkmark.circle" : "play.circle", tr(style.english, style.korean)) { onTap(.read(style)) }
            }
            child("square.stack", tr("Photograph several pages, then read", "여러 쪽 찍어 두고 읽기")) { onTap(.collectPages) }
            child("headphones", tr("Listen again", "다시 듣기")) { onTap(.open(.readings)) }
        }
        group(.walk, icon: "figure.walk", color: .hudOK, title: tr("Stories for a walk", "산책 이야기")) {
            if viewModel.walk != nil { child("stop.circle", tr("End the story", "이야기 끝내기")) { onTap(.endWalk) } }
            ForEach(WalkStory.lengths, id: \.self) { minutes in
                child("play.circle", tr("\(minutes) minutes", "\(minutes)분 걸을 때")) { onTap(.walk(minutes)) }
            }
        }
        row(viewModel.listeningPlace == .glasses ? "eyeglasses" : "hifispeaker", color: .hudOK,
            title: viewModel.listeningPlace == .glasses ? tr("Sound: glasses", "안경으로 듣는 중")
                                                        : tr("Sound: other Bluetooth", "다른 블루투스로 듣는 중"),
            trailing: "arrow.left.arrow.right") { onTap(.listeningPlace) }
        if AppFeatures.youTube {
            group(.youTube, icon: "play.rectangle", color: .hudBad, title: tr("YouTube", "유튜브")) {
                ForEach(playlists.items) { item in
                    child("play.circle", item.name) { onTap(.playlist(item.name, shuffle: false)) }
                }
                child("pencil", playlists.items.isEmpty ? tr("Register a playlist", "재생목록 등록") : tr("Manage playlists", "재생목록 관리")) {
                    onTap(.open(.playlists))
                }
            }
        }
        row(title: tr("Talk with Claude", "클로드와 대화"), trailing: "arrow.up.forward", action: { onTap(.talk) }) {
            WaveLetter.claude.fill(Color.hudInk).frame(width: 24, height: 24)
        }
            .accessibilityHint(tr("Opens the Claude app", "누르면 클로드 앱이 열려요"))
    }

    private var bottomBar: some View {
        HStack {
            Button { onTap(.open(.settings)) } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 21))
                    .foregroundStyle(Color.hudInk)
                    .frame(width: HUDMetrics.button, height: HUDMetrics.button)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("Settings", "설정"))
            Spacer()
            Button { onTap(.newConversation) } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.hudBackground)
                    .frame(width: HUDMetrics.button, height: HUDMetrics.button)
                    .background(Color.hudCyan, in: Circle())
            }
            .accessibilityLabel(tr("Reset conversation", "대화 새로 시작"))
        }
        .buttonStyle(.press)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }

    // MARK: - Rows

    private func chevron(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.hudMuted)
    }

    private func row(_ icon: String, color: Color, title: String, trailing: String?, action: @escaping () -> Void) -> some View {
        row(title: title, trailing: trailing, action: action) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(color)
        }
    }

    private func row<Icon: View>(title: String, trailing: String?, action: @escaping () -> Void, @ViewBuilder icon: () -> Icon) -> some View {
        let icon = icon()
        return Button(action: action) {
            HStack(spacing: 16) {
                icon.frame(width: 28)
                Text(title).font(.body).foregroundStyle(Color.hudInk).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                if let trailing { chevron(trailing) }
            }
            .padding(.horizontal, 24)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }

    @ViewBuilder
    private func group<Children: View>(_ id: FunctionGroup, icon: String, color: Color, title: String,
                                       @ViewBuilder children: () -> Children) -> some View {
        let isOpen = openGroups.contains(id)
        row(icon, color: color, title: title, trailing: isOpen ? "chevron.down" : "chevron.right") {
            withAnimation(.easeInOut(duration: 0.2)) {
                if isOpen { openGroups.remove(id) } else { openGroups.insert(id) }
            }
        }
        .accessibilityValue(isOpen ? tr("open", "펼쳐짐") : tr("closed", "접힘"))
        if isOpen { children() }
    }

    private func child(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 18)).foregroundStyle(Color.hudInk).frame(width: 26)
                Text(title).font(.body).foregroundStyle(Color.hudInk).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.leading, 46)
            .padding(.trailing, 24)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
    }
}

import SwiftUI

/// The pages of the settings: what is used every day, and everything technical behind one entry at the end (user, 2027-01-01:
/// "코드나 api 와 같은 기술적인 것과 기능 설정을 분리하고 깔끔하게")
enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case reading, sound, meeting, ways, glasses, others, screen, advanced
    case readAloud, readExplain, readPhotos, readThink, readKept
    case listening, voices
    case names, claudeApp, kakao, youTube
    case api, keys, engines, link, pictures, about

    static let groups: [[SettingsPage]] = [[.reading, .meeting, .ways], [.sound, .glasses, .screen], [.others], [.advanced]]
    static var apps: [SettingsPage] { [.names, .claudeApp, .kakao] + (AppFeatures.youTube ? [.youTube] : []) }
    /// What belongs together stands together (user, 2027-01-01: "기능 안에 기능 관련 있는 기능이 모여야 찾기 쉬워")
    static let book: [SettingsPage] = [.readAloud, .readExplain, .readPhotos, .readThink, .readKept]
    static let voice: [SettingsPage] = [.listening, .voices]
    static let technical: [SettingsPage] = [.api, .keys, .link, .pictures, .engines, .about]

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reading: return tr("Reading", "독서")
        case .readAloud: return tr("Reading aloud", "읽기")
        case .readExplain: return tr("Explanations", "설명")
        case .readPhotos: return tr("Taking pictures", "촬영")
        case .readThink: return tr("Thinking along", "생각하며 읽기")
        case .readKept: return tr("Records", "기록")
        case .listening: return tr("Listening to me", "내 말 듣기")
        case .voices: return tr("Voices", "목소리")
        case .names: return tr("Names", "부르는 이름")
        case .claudeApp: return tr("Claude app", "클로드 앱")
        case .kakao: return tr("KakaoTalk", "카카오톡")
        case .youTube: return tr("YouTube playlists", "유튜브 재생목록")
        case .sound: return tr("Sound and voice", "소리와 목소리")
        case .meeting: return tr("Meetings and translation", "회의와 번역")
        case .ways: return tr("Directions", "길 안내")
        case .glasses: return tr("Glasses and camera", "안경과 카메라")
        case .others: return tr("Names and other apps", "이름과 다른 앱")
        case .screen: return tr("Screen and power save", "화면과 절전")
        case .advanced: return tr("Advanced", "고급 설정")
        case .api: return tr("Claude key and costs", "클로드 키와 요금")
        case .keys: return tr("Other keys (Kakao)", "카카오 키와 그 밖의 키")
        case .engines: return tr("Downloads", "내려받은 목소리와 받아쓰기")
        case .link: return tr("Registering the glasses", "안경 등록")
        case .pictures: return tr("Pictures for questions", "질문 사진의 품질")
        case .about: return tr("About the app", "앱 정보")
        }
    }

    var icon: String {
        switch self {
        case .reading: return "book"
        case .readAloud: return "play.circle"
        case .readExplain: return "lightbulb"
        case .readPhotos: return "camera"
        case .readThink: return "brain"
        case .readKept: return "clock.arrow.circlepath"
        case .sound: return "speaker.wave.2"
        case .listening: return "mic"
        case .voices: return "waveform"
        case .names: return "person.wave.2"
        case .claudeApp: return "bubble.left.and.bubble.right"
        case .kakao: return "message"
        case .youTube: return "play.rectangle"
        case .meeting: return "person.2.wave.2"
        case .ways: return "map"
        case .glasses: return "eyeglasses"
        case .others: return "square.grid.2x2"
        case .screen: return "sun.max"
        case .advanced: return "gearshape.2"
        case .api: return "creditcard"
        case .keys: return "key"
        case .engines: return "arrow.down.circle"
        case .link: return "link"
        case .pictures: return "photo"
        case .about: return "info.circle"
        }
    }
}

/// One choice, large and on a page of its own
struct ChoiceList<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let values: [Value]
    let name: (Value) -> String
    /// To be heard before it is chosen
    var sample: ((Value) -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            ForEach(values, id: \.self) { value in
                Button {
                    selection = value
                    dismiss()
                } label: {
                    HStack {
                        Text(name(value)).foregroundStyle(Color.hudInk)
                        Spacer()
                        if value == selection { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.hudCyan) }
                    }
                    .padding(.vertical, 5)
                }
                .accessibilityAddTraits(value == selection ? .isSelected : [])
            }
            .hudSection()
            if let sample {
                Section {
                    ForEach(values, id: \.self) { value in
                        Button { sample(value) } label: { Label(tr("Hear: \(name(value))", "\(name(value)) 들어보기"), systemImage: "play.circle") }
                    }
                }
                .hudSection()
            }
        }
        .listStyle(.insetGrouped)
        .hudList()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What a function does: closed until "보기" is tapped (user, 2027-01-01), closed again by the next tap
struct FoldedNote: View {
    let text: String
    @State private var isOpen = false

    init(_ text: String) { self.text = text }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation { isOpen.toggle() } } label: {
                Label(isOpen ? tr("Close", "설명 닫기") : tr("How it works", "설명 보기"), systemImage: isOpen ? "chevron.up" : "chevron.down").font(.subheadline)
            }
            .buttonStyle(.press)
            if isOpen { Text(text).font(.subheadline).lineSpacing(4).foregroundStyle(Color.hudInk) }
        }
    }
}

/// How long the microphone stays on beside a book without a talk: to the second (user, 2027-01-02: "내가 초단위부터 설정 가능해야지")
struct HearingLimitPage: View {
    @Binding var seconds: Int
    /// What was chosen before "until the end" was switched on
    @State private var before = HearingLimit.standard

    private var toEnd: Binding<Bool> {
        Binding(get: { seconds == HearingLimit.untilEnd }, set: { on in
            if on { before = seconds }
            seconds = on ? HearingLimit.untilEnd : before
        })
    }
    private var minutes: Binding<Int> { Binding(get: { seconds / 60 }, set: { seconds = HearingLimit.offered(max($0 * 60 + seconds % 60, 1)) }) }
    private var rest: Binding<Int> { Binding(get: { seconds % 60 }, set: { seconds = HearingLimit.offered(max(seconds / 60 * 60 + $0, 1)) }) }

    var body: some View {
        List {
            Section {
                Toggle(tr("Until the reading ends", "독서를 끝낼 때까지 듣기"), isOn: toEnd)
                if seconds != HearingLimit.untilEnd {
                    HStack(spacing: 0) {
                        wheel(tr("Minutes", "분"), minutes, 0...(HearingLimit.range.upperBound / 60)) { tr("\($0) min", "\($0)분") }
                        wheel(tr("Seconds", "초"), rest, 0...59) { tr("\($0) s", "\($0)초") }
                    }
                }
            } footer: {
                Text(tr("Counted from the end of your talk with the app, and anew after every talk. Then the microphone goes off; photographed pages and explanations stay. Press the microphone button to speak again. At least 5 seconds. While reading you can also say “듣는 시간 10분으로 바꿔 줘”.",
                        "민자와 나눈 이야기가 끝난 때부터 세고, 다시 이야기하면 처음부터 다시 세요. 시간이 지나면 마이크만 꺼지고, 찍어 둔 쪽과 설명은 그대로 남아요. 마이크 버튼을 누르면 다시 들어요. 가장 짧게는 5초예요. 독서 중에는 “30초만 들어”, “듣는 시간 10분으로 바꿔 줘”라고 말해도 돼요."))
            }
            .hudSection()
        }
        .listStyle(.insetGrouped)
        .hudList()
        .navigationTitle(tr("Microphone off after", "말씀이 없으면 마이크 끄기"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func wheel(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>, name: @escaping (Int) -> String) -> some View {
        Picker(title, selection: value) {
            ForEach(Array(range), id: \.self) { Text(name($0)).tag($0) }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

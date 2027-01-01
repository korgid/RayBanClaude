import Foundation

/// What the user reads and hears about the two models (`EngineStore`)
struct EngineStatus: Equatable {
    var line: String
    var offersMobileData = false
    var offersAgain = false
    var isWaiting = false
    /// For Settings
    var voice: String
    var meeting: String
}

extension EngineStore {
    /// nil: everything is there, nothing to say
    var status: EngineStatus? {
        guard !isDone else { return nil }
        let missing = EnginePack.Kind.allCases.filter { !isReady($0) }
        let inTheMeantime = missing.contains(.voice)
            ? missing.contains(.meeting)
                ? tr("Until then I speak with the iPhone's voice; meeting listening and translation come afterwards.", "그동안은 아이폰 목소리로 말하고, 회의듣기와 번역은 다 받은 뒤에 쓸 수 있어요.")
                : tr("Until then I speak with the iPhone's voice.", "그동안은 아이폰 목소리로 말해요.")
            : tr("Meeting listening and translation come afterwards.", "새 목소리는 준비됐고, 회의듣기와 번역은 다 받은 뒤에 쓸 수 있어요.")
        var status = EngineStatus(line: "", voice: word(.voice), meeting: word(.meeting))
        let now = missing.compactMap { states[$0] }
        if let short = now.compactMap({ state -> Int64? in if case .noSpace(let bytes) = state { return bytes }; return nil }).max(), !now.contains(where: isMoving) {
            let megabytes = Int(short / 1_000_000) + 1
            status.line = tr("The iPhone is too full for the voice and speech models: about \(megabytes) MB more are needed. Make room and open the app again.",
                             "저장 공간이 모자라 엔진을 받지 못했어요. 약 \(megabytes)MB를 비우고 앱을 다시 열면 이어서 받아요.")
            status.offersAgain = true
        } else if now.contains(.unpacking), !now.contains(where: isLoading) {
            status.line = tr("Unpacking the voice and speech models. Almost done.", "받은 엔진을 풀고 있어요. 곧 끝나요.")
        } else if network == .none {
            status.line = tr("The voice and speech models are fetched as soon as there is Wi-Fi (once only, about 290 MB). \(inTheMeantime)",
                             "인터넷에 연결되면 엔진을 받을게요. 처음 한 번만 받으면 돼요. \(inTheMeantime)")
            status.isWaiting = true
        } else if waitsForWifi {
            status.line = tr("The voice and speech models are fetched over Wi-Fi (once only). \(inTheMeantime)",
                             "와이파이에 연결되면 엔진을 받을게요. 처음 한 번만 받으면 돼요. \(inTheMeantime)")
            status.offersMobileData = true
            status.isWaiting = true
        } else if now.contains(.failed), !now.contains(where: isMoving) {
            status.line = tr("The voice and speech models could not be fetched. \(inTheMeantime)", "엔진을 받지 못했어요. 인터넷을 확인하고 다시 받아 주세요. \(inTheMeantime)") + (problem.map { " (\($0))" } ?? "")
            status.offersAgain = true
        } else if now.allSatisfy({ $0 == .checking }) {
            status.line = tr("Checking the voice and speech models. One moment.", "엔진이 온전한지 확인하고 있어요. 잠시면 돼요.")
        } else {
            status.line = tr("Fetching the voice and speech models: \(percent) %. Once only, also while the iPhone is locked. \(inTheMeantime)",
                             "엔진을 받는 중이에요. \(percent)%. 처음 한 번만 받으면 되고, 화면을 꺼도 계속 받아요. \(inTheMeantime)")
        }
        return status
    }

    private func isLoading(_ state: State) -> Bool { if case .loading = state { return true }; return state == .queued }
    private func isMoving(_ state: State) -> Bool { isLoading(state) || state == .unpacking }

    func word(_ kind: EnginePack.Kind) -> String {
        switch states[kind] {
        case .ready?: return tr("Ready", "준비됨")
        case .checking?: return tr("Being checked", "확인 중")
        case .loading(let percent)?: return waitsForWifi ? tr("Waiting", "연결 기다림") : "\(percent)%"
        case .unpacking?: return tr("Being unpacked", "푸는 중")
        case .noSpace?: return tr("iPhone is full", "저장 공간 부족")
        case .failed?: return tr("Not fetched", "받지 못함")
        case .queued?, nil: return tr("Waiting", "차례 기다림")
        }
    }

    /// Meeting listening and live translation were asked for before their model is there. Apple's own recognition wrote down
    /// nothing from a room on the user's iPhone: a meeting listened to with it would be lost
    var whyNoMeeting: String? {
        guard !isReady(.meeting) else { return nil }
        let start = tr("I cannot listen to a meeting or translate yet.", "아직 회의듣기와 번역을 시작할 수 없어요.")
        switch states[.meeting] {
        case .checking?: return start + tr(" The model is being checked, please ask again in a moment.", " 엔진을 확인하는 중이니 잠시 뒤에 다시 말해 주세요.")
        case .unpacking?: return start + tr(" The model is being unpacked, please ask again in a moment.", " 엔진을 거의 다 준비했으니 잠시 뒤에 다시 말해 주세요.")
        case .noSpace?: return start + tr(" The iPhone is too full for the model.", " 저장 공간이 모자라 엔진을 받지 못했어요.")
        case .failed?: return start + tr(" The model could not be fetched. Open the app and try again.", " 엔진을 받지 못했어요. 앱 화면에서 다시 받기를 눌러 주세요.")
        default:
            return start + (waitsForWifi ? tr(" The model is fetched as soon as there is Wi-Fi.", " 와이파이에 연결되면 엔진을 받을게요.")
                : tr(" The model is being fetched, \(percent) percent so far.", " 엔진을 받는 중이에요. 지금 \(percent)퍼센트예요."))
        }
    }
}

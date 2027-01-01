import SwiftUI

/// The banner on the main screen while the models are still being fetched
struct EngineBanner: View {
    @ObservedObject var viewModel: SessionViewModel
    let status: EngineStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(status.line)
                .font(.hudMono(11, weight: .medium))
                .foregroundStyle(Color.hudInk)
                .fixedSize(horizontal: false, vertical: true)
            EngineButtons(viewModel: viewModel, status: status).font(.hudMono(12, weight: .medium))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .hudPanel(border: .hudLineStrong)
    }
}

private struct EngineButtons: View {
    @ObservedObject var viewModel: SessionViewModel
    let status: EngineStatus

    var body: some View {
        if status.offersMobileData {
            Button(tr("Use mobile data (up to 290 MB)", "모바일 데이터로 받기 (최대 290MB)")) { viewModel.engines.useMobileData() }
        }
        if status.offersAgain {
            Button(tr("Try again", "다시 받기")) { viewModel.engines.tryAgain() }
        }
    }
}

/// Settings: what is there and what is not
struct EngineSection: View {
    @ObservedObject var viewModel: SessionViewModel

    var body: some View {
        Section {
            LabeledContent(tr("New voice", "새 목소리"), value: viewModel.engineStatus?.voice ?? tr("Ready", "준비됨"))
            LabeledContent(tr("Writing down speech", "받아쓰기"), value: viewModel.engineStatus?.meeting ?? tr("Ready", "준비됨"))
            if let status = viewModel.engineStatus { EngineButtons(viewModel: viewModel, status: status) }
        } header: {
            HUDLabel(tr("Models on the iPhone", "아이폰에 받아 둔 엔진"))
        } footer: {
            FoldedNote(viewModel.engineStatus?.line ?? tr("Fetched once and kept, also when a new version is installed over this one. Deleting the app deletes them, too.",
                                                    "한 번 받아 두면 새 버전을 덮어서 설치해도 그대로 남아요. 앱을 지우면 함께 지워져요."))
        }
    }
}

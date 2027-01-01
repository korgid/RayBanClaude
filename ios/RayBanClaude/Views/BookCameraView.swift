import SwiftUI

/// Opened by the button "촬영", closed by the shutter unless several pages are photographed in one go: the only place where the iPhone's camera is seen
struct BookCameraView: View {
    @ObservedObject var viewModel: SessionViewModel
    let onPicture: (Data) -> Void
    /// Closed without a picture; true = by itself, because the camera is what empties the battery fastest
    let onClose: (Bool) -> Void
    private static let patience: UInt64 = 60_000_000_000
    @StateObject private var camera = BookCamera()
    @Environment(\.dismiss) private var dismiss
    @State private var hasFailed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreviewView(session: camera.session, shows: .resizeAspect) // all of what will be on the picture
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    Button { onClose(false) } label: {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(.black.opacity(0.5), in: Circle())
                    }
                    .accessibilityLabel(tr("Close", "닫기"))
                }
                // Reading oneself needs the open page only
                if viewModel.config.readingMode != .own {
                    Picker(tr("Pages", "쪽"), selection: $viewModel.takesSeveral) {
                        Text(tr("One page", "한 번 찍기")).tag(false)
                        Text(tr("Several pages", "여러 쪽 찍기")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .disabled(viewModel.stack.isOn || viewModel.collects) // these pictures belong together
                }
                Spacer()
                Text(hint)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    camera.shoot(goesOn: viewModel.takesSeveral) { picture in
                        guard let picture else { hasFailed = true; return }
                        hasFailed = false
                        guard viewModel.takesSeveral else {
                            onPicture(picture)
                            dismiss()
                            return
                        }
                        viewModel.bookStacked(picture)
                    }
                } label: {
                    Circle().fill(.white).frame(width: 72, height: 72)
                        .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 2).padding(5))
                }
                .disabled(camera.state != .ready)
                .opacity(camera.state == .ready ? 1 : 0.4)
                .accessibilityLabel(tr("Take the picture", "촬영"))
                if viewModel.takesSeveral, count > 0 {
                    HStack(spacing: 12) {
                        stackButton(tr("Delete the last", "마지막 지우기"), filled: false) { viewModel.removeLastStacked() }
                        stackButton(starts, filled: true) { viewModel.pagesCollected() }
                    }
                    .disabled(camera.state == .shooting)
                }
            }
            .buttonStyle(.press)
            .padding(20)
        }
        .task { if !DemoMode.isActive { await camera.start() } }
        // Begins anew with every picture
        .task(id: viewModel.stack.total) {
            repeat {
                do { try await Task.sleep(nanoseconds: Self.patience) } catch { return }
            } while camera.state == .shooting
            onClose(true)
        }
        .onDisappear { camera.stop() }
    }

    private var count: Int { viewModel.stack.waiting.count }
    private var starts: String {
        viewModel.config.readingMode == .aloud ? tr("Read (\(count))", "읽기 시작 (\(count)장)") : tr("Explain (\(count))", "설명 시작 (\(count)장)")
    }

    private func stackButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(filled ? Color.black : Color.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(filled ? Color.white : Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var hint: String {
        switch camera.state {
        case .refused: return tr("Allow the camera in iPhone Settings → Minja.", "아이폰 설정 → 민자에서 카메라를 켜 주세요.")
        case .failed: return tr("The camera could not start.", "카메라를 켜지 못했어요. 닫고 다시 눌러 주세요.")
        case .shooting: return tr("Hold still.", "잠깐 그대로 있어 주세요.")
        case .starting, .ready:
            if !hasFailed, viewModel.takesSeveral, let missing = viewModel.stackHint { return missing }
            if !hasFailed, viewModel.takesSeveral, count > 0 { return tr("\(count) taken. Turn the page and press again.", "\(count)장 찍었어요. 책을 넘기고 또 눌러 주세요.") }
            return hasFailed ? tr("No picture came. Press again.", "사진이 찍히지 않았어요. 한 번 더 눌러 주세요.") : tr("The whole book in view, then press.", "책 전체가 보이게 맞추고 버튼을 눌러 주세요.")
        }
    }
}

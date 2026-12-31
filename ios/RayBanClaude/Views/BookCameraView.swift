import SwiftUI

/// Opened by the button "촬영", closed by the shutter: the only place where the iPhone's camera is seen
struct BookCameraView: View {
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
                Spacer()
                Text(hint)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button {
                    camera.shoot { picture in
                        guard let picture else { hasFailed = true; return }
                        onPicture(picture)
                        dismiss()
                    }
                } label: {
                    Circle().fill(.white).frame(width: 72, height: 72)
                        .overlay(Circle().strokeBorder(.black.opacity(0.35), lineWidth: 2).padding(5))
                }
                .disabled(camera.state != .ready)
                .opacity(camera.state == .ready ? 1 : 0.4)
                .accessibilityLabel(tr("Take the picture", "촬영"))
            }
            .padding(20)
        }
        .task { await camera.start() }
        .task {
            repeat {
                do { try await Task.sleep(nanoseconds: Self.patience) } catch { return }
            } while camera.state == .shooting
            onClose(true)
        }
        .onDisappear { camera.stop() }
    }

    private var hint: String {
        switch camera.state {
        case .refused: return tr("Allow the camera in iPhone Settings → Minja.", "아이폰 설정 → 민자에서 카메라를 켜 주세요.")
        case .failed: return tr("The camera could not start.", "카메라를 켜지 못했어요. 닫고 다시 눌러 주세요.")
        case .shooting: return tr("Hold still.", "잠깐 그대로 있어 주세요.")
        case .starting, .ready:
            return hasFailed ? tr("No picture came. Press again.", "사진이 찍히지 않았어요. 한 번 더 눌러 주세요.") : tr("The whole book in view, then press.", "책 전체가 보이게 맞추고 버튼을 눌러 주세요.")
        }
    }
}

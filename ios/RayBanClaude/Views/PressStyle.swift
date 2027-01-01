import SwiftUI
import UIKit

/// A light tap that is felt, once per press: a button and what it starts may both ask for it
@MainActor
enum Haptics {
    private static let generator = UIImpactFeedbackGenerator(style: .medium)
    private static var last = Date.distantPast
    private static let gap: TimeInterval = 0.35

    static func tap() {
        let now = Date()
        guard now.timeIntervalSince(last) >= gap else { return }
        last = now
        generator.impactOccurred()
        generator.prepare()
    }
}

/// Gives way and is felt; `content` gets told when it is down, for a moment longer than the finger: a short tap would not be seen
struct PressFeel<Content: View>: View {
    let isPressed: Bool
    @ViewBuilder let content: (Bool) -> Content
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var lingers = false

    var body: some View {
        let isDown = isPressed || lingers
        content(isDown)
            .scaleEffect(isDown && !reducesMotion ? 0.93 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(.easeOut(duration: isDown ? 0.05 : 0.18), value: isDown)
            .onChange(of: isPressed) { _, pressed in
                if pressed {
                    Haptics.tap()
                    lingers = true
                } else {
                    Task {
                        try? await Task.sleep(nanoseconds: 120_000_000)
                        lingers = false
                    }
                }
            }
    }
}

/// Every button of the app that draws itself: it gives way, turns darker and is felt (user, 2027-01-01: "눌러도 눌려진 느낌이 없어")
struct PressStyle: ButtonStyle {
    enum Look {
        /// Only the label
        case plain
        /// The label in the accent color, like a system button in a list
        case tinted
        /// On a soft surface of its own
        case box(Color)
    }
    var look = Look.plain

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous)
        PressFeel(isPressed: configuration.isPressed) { isDown in
            switch look {
            case .plain:
                configuration.label
                    .opacity(isDown ? 0.55 : 1)
                    .background(Color.hudInk.opacity(isDown ? 0.14 : 0), in: shape)
            case .tinted:
                configuration.label
                    .foregroundStyle(.tint)
                    .opacity(isDown ? 0.55 : 1)
                    .background(Color.hudInk.opacity(isDown ? 0.14 : 0), in: shape)
            case .box(let color):
                configuration.label
                    .foregroundStyle(color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(color.opacity(isDown ? 0.38 : 0.13), in: shape)
                    .overlay(shape.strokeBorder(color.opacity(isDown ? 0.9 : 0), lineWidth: 1.5))
                    .contentShape(shape)
            }
        }
    }
}

extension ButtonStyle where Self == PressStyle {
    static var press: PressStyle { PressStyle() }
    static var pressTinted: PressStyle { PressStyle(look: .tinted) }
    static func pressBox(_ color: Color) -> PressStyle { PressStyle(look: .box(color)) }
}

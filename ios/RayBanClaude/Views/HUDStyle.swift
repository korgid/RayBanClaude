import SwiftUI
import UIKit

// Look of the Claude app: warm paper tones, a clay accent, serif headlines, soft rounded cards.
// Every color has a light and a dark value and follows the interface style chosen in Settings
// (see AppearanceController). All UI colors live here – mode colors stay in VisionMode.
// The "hud" names are kept from the earlier look so that the views did not have to change.

extension UIColor {
    /// Color with one value for the light and one for the dark interface style (24-bit values like 0xC96442)
    static func adaptive(light: UInt32, dark: UInt32, lightOpacity: CGFloat = 1, darkOpacity: CGFloat = 1) -> UIColor {
        UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let rgb = isDark ? dark : light
            return UIColor(
                red: CGFloat((rgb >> 16) & 0xFF) / 255.0,
                green: CGFloat((rgb >> 8) & 0xFF) / 255.0,
                blue: CGFloat(rgb & 0xFF) / 255.0,
                alpha: isDark ? darkOpacity : lightOpacity
            )
        }
    }

    static let hudInk = UIColor.adaptive(light: 0x1F1E1D, dark: 0xF5F4EE)
}

extension Color {
    /// Color from a 24-bit value like 0x49E2FF
    init(rgb: UInt32, opacity: Double = 1) {
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255.0,
            green: Double((rgb >> 8) & 0xFF) / 255.0,
            blue: Double(rgb & 0xFF) / 255.0,
            opacity: opacity
        )
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32, opacity: CGFloat = 1) -> Color {
        Color(uiColor: .adaptive(light: light, dark: dark, lightOpacity: opacity, darkOpacity: opacity))
    }

    /// Paper – base of all surfaces
    static let hudBackground = adaptive(0xFAF9F5, 0x262624)
    /// Cards and fields
    static let hudSurface = adaptive(0xFFFFFF, 0x30302E)
    /// Card over the camera image
    static let hudPanel = adaptive(0xFFFFFF, 0x30302E, opacity: 0.92)
    /// Clay – primary color
    static let hudCyan = adaptive(0xC96442, 0xD97757)
    /// Ochre – secondary color (user, timer, follow-up questions)
    static let hudGold = adaptive(0x8F6417, 0xE0B062)
    /// Hairlines
    static let hudLine = adaptive(0xE8E6DC, 0x3D3D3A)
    static let hudLineStrong = adaptive(0xD1CFC5, 0x55554F)
    /// Text
    static let hudInk = Color(uiColor: .hudInk)
    static let hudMuted = adaptive(0x73726C, 0xA6A49B)
    /// Status colors
    static let hudOK = adaptive(0x2E7D4F, 0x6FCF97)
    static let hudWarn = adaptive(0xA86B12, 0xE5B454)
    static let hudBad = adaptive(0xC0392B, 0xF0736A)
    /// Soft fills and rings in the accent color
    static let hudGlow = adaptive(0xC96442, 0xD97757, opacity: 0.16)
    static let hudRing = adaptive(0xC96442, 0xD97757, opacity: 0.26)
    static let hudRingStrong = adaptive(0xC96442, 0xD97757, opacity: 0.55)
    static let hudGrid = adaptive(0xC96442, 0xD97757, opacity: 0.05)
    /// Center of the mocked-up camera image in demo mode
    static let hudViewfinder = Color(rgb: 0x1A2129)
}

extension Font {
    /// Text typeface for status lines, labels and numbers
    static func hudMono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }

    /// Serif headline typeface
    static func hudDisplay(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

/// Soft rounded cards
enum HUDMetrics {
    static let radius: CGFloat = 12
    static let hairline: CGFloat = 1
}

// MARK: - Panels

/// Card: surface, hairline, optional soft shadow (`glow`) and color tint. `accent` is kept for the callers
/// but no longer draws an edge. Content is not clipped (the halo of the microphone button extends past the edge).
struct HUDPanelModifier: ViewModifier {
    var border: Color = .hudLine
    var glow: Color?
    var accent: Color?
    var tint: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous)
        content
            .background {
                ZStack(alignment: .leading) {
                    shape.fill(.ultraThinMaterial).opacity(0.6)
                    shape.fill(Color.hudPanel)
                    if let tint {
                        shape.fill(tint.opacity(0.14))
                    }
                }
                .clipShape(shape)
                .shadow(color: glow == nil ? .clear : Color.black.opacity(0.12), radius: glow == nil ? 0 : 10, y: 2)
            }
            .overlay(shape.strokeBorder(border, lineWidth: HUDMetrics.hairline))
    }
}

extension View {
    func hudPanel(border: Color = .hudLine, glow: Color? = nil, accent: Color? = nil, tint: Color? = nil) -> some View {
        modifier(HUDPanelModifier(border: border, glow: glow, accent: accent, tint: tint))
    }

    /// The earlier look let content glow; the Claude look is flat, so this draws nothing
    func hudGlow(_ color: Color = .hudCyan, radius: CGFloat = 6) -> some View {
        shadow(color: .clear, radius: 0)
    }

    /// Background and rows for lists in settings, memory and guides
    func hudList() -> some View {
        scrollContentBackground(.hidden)
            .background(HUDBackdrop().ignoresSafeArea())
            .tint(.hudCyan)
    }

    /// Row surface of a list section
    func hudSection() -> some View {
        listRowBackground(Color.hudPanel)
            .listRowSeparatorTint(.hudLine)
    }
}

/// The earlier look drew corner brackets here; the Claude look has none, so the path stays empty
struct HUDCorners: Shape {
    var length: CGFloat = 12

    func path(in rect: CGRect) -> Path { Path() }
}

/// Plain paper background
struct HUDBackdrop: View {
    var body: some View {
        Color.hudBackground.allowsHitTesting(false)
    }
}

/// Small label in technical type, e.g. section headers
struct HUDLabel: View {
    let text: String
    var color: Color = .hudCyan

    init(_ text: String, color: Color = .hudCyan) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .textCase(nil)
            .foregroundStyle(color)
    }
}

extension Section where Parent == HUDLabel, Content: View, Footer == EmptyView {
    /// List section with a HUD label as header
    init(hud title: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { HUDLabel(title) })
    }
}

/// Number of a guide step as a HUD counter
struct HUDStepBadge: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.hudMono(13, weight: .semibold))
            .foregroundStyle(Color.hudCyan)
            .frame(width: 24, height: 24)
            .background(Color.hudGlow.opacity(0.35), in: RoundedRectangle(cornerRadius: HUDMetrics.radius))
            .overlay(RoundedRectangle(cornerRadius: HUDMetrics.radius).strokeBorder(Color.hudCyan, lineWidth: HUDMetrics.hairline))
            .hudGlow(radius: 4)
    }
}

// MARK: - Buttons

/// Rounded button: filled (primary action) or outlined
struct HUDButtonStyle: ButtonStyle {
    var color: Color = .hudCyan
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: HUDMetrics.radius, style: .continuous)
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .textCase(nil)
            .foregroundStyle(filled ? Color.hudBackground : color)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(filled ? color : color.opacity(0.08), in: shape)
            .overlay(shape.strokeBorder(color.opacity(filled ? 1 : 0.7), lineWidth: HUDMetrics.hairline))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

// MARK: - Halo of the microphone button

/// Soft, slowly breathing halo around the microphone button while the app waits for the wake word.
/// With "Reduce Motion" enabled, it stands still.
struct ReactorRings: View {
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let period = 4.2

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            let pulse = reduceMotion ? 1 : 0.72 + 0.28 * cos(2 * Double.pi * time / Self.period)
            ZStack {
                Circle().fill(Color.hudGlow).opacity(pulse)
                Circle()
                    .strokeBorder(Color.hudRing, lineWidth: HUDMetrics.hairline)
                    .frame(width: diameter * 0.82, height: diameter * 0.82)
            }
        }
        .frame(width: diameter, height: diameter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Navigation bar

@MainActor
enum HUDAppearance {
    /// Navigation bar titles (Settings, Memory …): large titles in serif type
    static func apply() {
        let bar = UINavigationBar.appearance()
        let large = UIFont.systemFont(ofSize: 30, weight: .semibold)
        let serif = large.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 30) } ?? large
        bar.largeTitleTextAttributes = [.font: serif, .foregroundColor: UIColor.hudInk]
        bar.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: UIColor.hudInk,
        ]
    }
}

// MARK: - Light and dark

/// Applies the interface style chosen in Settings to every window, so sheets follow as well.
@MainActor
enum AppearanceController {
    static func apply(_ config: ClaudeConfig, now: Date = Date()) {
        let style = config.interfaceStyle(at: now)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows where window.overrideUserInterfaceStyle != style {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

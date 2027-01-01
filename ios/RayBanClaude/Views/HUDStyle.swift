import SwiftUI
import UIKit

// Look of the Claude app on the iPhone: white, black type, gray round buttons, a pale blue bubble for the user's words.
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

    static let hudInk = UIColor.adaptive(light: 0x0B0B0B, dark: 0xF5F5F5)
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

    /// Base of the main screen
    static let hudBackground = adaptive(0xFFFFFF, 0x1A1A1A)
    /// Behind the cards of lists (settings, records)
    static let hudGrouped = adaptive(0xF4F4F4, 0x111111)
    /// Fields and tiles
    static let hudSurface = adaptive(0xF1F1F1, 0x2C2C2C)
    /// Cards and list rows
    static let hudPanel = adaptive(0xFFFFFF, 0x242424)
    /// Primary color: black on white, white on black
    static let hudCyan = adaptive(0x000000, 0xFFFFFF)
    /// Round buttons, and the one that is switched on
    static let hudFill = adaptive(0xF1F1F1, 0x2C2C2C)
    static let hudFillStrong = adaptive(0xE2E2E2, 0x454545)
    /// The user's own words
    static let hudBubble = adaptive(0xE6EFFA, 0x2B3A4E)
    /// Switches in settings
    static let hudSwitch = adaptive(0x2F6FDE, 0x4C8BF5)
    /// Icons of the functions in the side menu
    static let hudRose = adaptive(0xB9476F, 0xE07A9E)
    static let hudViolet = adaptive(0x6A5BD6, 0x9D90F5)
    /// Ochre – meetings, timers, approvals
    static let hudGold = adaptive(0x8F6417, 0xE0B062)
    /// Hairlines
    static let hudLine = adaptive(0xE2E2E2, 0x3A3A3A)
    static let hudLineStrong = adaptive(0xC6C6C6, 0x555555)
    /// Text
    static let hudInk = Color(uiColor: .hudInk)
    static let hudMuted = adaptive(0x666666, 0xA6A6A6)
    /// Status colors
    static let hudOK = adaptive(0x2E7D4F, 0x6FCF97)
    static let hudWarn = adaptive(0xA86B12, 0xE5B454)
    static let hudBad = adaptive(0xC0392B, 0xF0736A)
    /// Soft fill
    static let hudGlow = adaptive(0x000000, 0xFFFFFF, opacity: 0.10)
}

extension Font {
    /// Text typeface for status lines, labels and numbers
    static func hudMono(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight)
    }

    /// Headlines of cards
    static func hudDisplay(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight)
    }
}

/// Soft rounded cards
enum HUDMetrics {
    static let radius: CGFloat = 16
    /// Round buttons, large enough for a thumb
    static let button: CGFloat = 44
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
            .toggleStyle(SwitchToggleStyle(tint: .hudSwitch))
    }

    /// Row surface of a list section
    func hudSection() -> some View {
        listRowBackground(Color.hudPanel)
            .listRowSeparatorTint(.hudLine)
    }
}

/// Plain background of lists
struct HUDBackdrop: View {
    var body: some View {
        Color.hudGrouped.allowsHitTesting(false)
    }
}

/// Small label in technical type, e.g. section headers
struct HUDLabel: View {
    let text: String
    var color: Color = .hudMuted

    init(_ text: String, color: Color = .hudMuted) {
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
        PressFeel(isPressed: configuration.isPressed) { isDown in
            configuration.label
                .font(.system(size: 15, weight: .semibold))
                .textCase(nil)
                .foregroundStyle(filled ? Color.hudBackground : color)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(filled ? color : color.opacity(0.08), in: shape)
                .overlay(shape.strokeBorder(color.opacity(filled ? 1 : 0.7), lineWidth: HUDMetrics.hairline))
                .contentShape(shape)
                .opacity(isDown ? 0.6 : 1)
        }
    }
}

// MARK: - Navigation bar

@MainActor
enum HUDAppearance {
    /// Navigation bar titles (Settings, records …)
    static func apply() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: UIColor.hudInk]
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

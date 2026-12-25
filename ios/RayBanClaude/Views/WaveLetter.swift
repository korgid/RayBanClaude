import SwiftUI

/// The signs of the two sound buttons, letters drawn as a sound wave (chosen by the user from three drafts):
/// M = this app listens, C = spoken conversation in the Claude app. Drawn in a box of 24 x 24, lines only.
enum WaveLetter: Shape {
    case own
    case claude

    private static let box: CGFloat = 24
    private static let lineWidth: CGFloat = 2.2
    private static let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / Self.box
        let place = CGAffineTransform(translationX: rect.midX - Self.box / 2 * scale, y: rect.midY - Self.box / 2 * scale)
            .scaledBy(x: scale, y: scale)
        return letter.strokedPath(Self.style).applying(place)
    }

    private var letter: Path {
        switch self {
        case .own: return Self.wave
        case .claude: return Self.ringWithBars
        }
    }

    /// One beat of a wave that reads as M
    private static let wave = Path { path in
        path.addLines([
            CGPoint(x: 1, y: 13), CGPoint(x: 3.5, y: 13), CGPoint(x: 7, y: 4), CGPoint(x: 12, y: 19),
            CGPoint(x: 17, y: 4), CGPoint(x: 20.5, y: 13), CGPoint(x: 23, y: 13),
        ])
    }

    /// A ring open to the right (C) around three bars
    private static let ringWithBars = Path { path in
        let center = CGPoint(x: 11.87, y: 12)
        let opening = Angle.degrees(45.7)
        path.addArc(center: center, radius: 9.5, startAngle: -opening, endAngle: opening, clockwise: true)
        [(x: 9.0, top: 10.0, bottom: 14.0), (x: 13.0, top: 7.8, bottom: 16.2), (x: 17.0, top: 10.0, bottom: 14.0)].forEach { bar in
            path.move(to: CGPoint(x: bar.x, y: bar.top))
            path.addLine(to: CGPoint(x: bar.x, y: bar.bottom))
        }
    }
}

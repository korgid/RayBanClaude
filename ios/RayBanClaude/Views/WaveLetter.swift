import SwiftUI

/// The two sound buttons in the input field: a letter drawn as a sound wave. M = this app, C = the Claude app.
struct WaveLetter: Shape {
    /// One bar of the wave in a box from 0 to 1 (y grows downwards)
    struct Bar {
        let x: CGFloat
        let top: CGFloat
        let bottom: CGFloat
    }

    let bars: [Bar]
    /// Thickness of a bar as a part of the box
    var thickness: CGFloat = 0.1

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
        let width = side * thickness
        return Path { path in
            bars.forEach { bar in
                let box = CGRect(x: origin.x + bar.x * side - width / 2, y: origin.y + bar.top * side,
                                 width: width, height: max((bar.bottom - bar.top) * side, width))
                path.addRoundedRect(in: box, cornerSize: CGSize(width: width / 2, height: width / 2))
            }
        }
    }
}

extension WaveLetter {
    // Provisional until the user has chosen one of the three drafts
    static let own = WaveLetter(bars: [
        Bar(x: 0.10, top: 0.12, bottom: 0.88), Bar(x: 0.30, top: 0.24, bottom: 0.52), Bar(x: 0.50, top: 0.42, bottom: 0.68),
        Bar(x: 0.70, top: 0.24, bottom: 0.52), Bar(x: 0.90, top: 0.12, bottom: 0.88),
    ])
    static let claude = WaveLetter(bars: [
        Bar(x: 0.10, top: 0.34, bottom: 0.66), Bar(x: 0.30, top: 0.14, bottom: 0.38), Bar(x: 0.30, top: 0.62, bottom: 0.86),
        Bar(x: 0.50, top: 0.08, bottom: 0.24), Bar(x: 0.50, top: 0.76, bottom: 0.92), Bar(x: 0.70, top: 0.08, bottom: 0.24),
        Bar(x: 0.70, top: 0.76, bottom: 0.92), Bar(x: 0.90, top: 0.16, bottom: 0.32), Bar(x: 0.90, top: 0.68, bottom: 0.84),
    ])
}

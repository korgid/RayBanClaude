import Foundation

/// Takes shadows off a picture of a page: a hand, the head or the curve of the paper leaves parts darker, and print is read
/// worse there (user, 2026-12-31). Every spot is compared with the paper around it, so ink stays dark and paper becomes white.
enum EvenLight {
    /// - Parameters:
    ///   - gray: one byte for each dot, line by line, 0 = black
    /// - Returns: the same picture evenly lit; unchanged when the numbers do not fit together
    static func evened(_ gray: [UInt8], width: Int, height: Int) -> [UInt8] {
        guard width > 0, height > 0, gray.count == width * height else { return gray }
        let cell = max(max(width, height) / cellsAlong, smallestCell)
        let columns = (width + cell - 1) / cell
        let rows = (height + cell - 1) / cell
        let paper = smoothed(paperLight(gray, width: width, height: height, cell: cell, columns: columns, rows: rows), columns: columns, rows: rows)
        // Between the middles of the cells the light changes gradually, otherwise their edges would show
        let across = (0..<width).map { place($0, cell: cell, count: columns) }
        var result = gray
        result.withUnsafeMutableBufferPointer { (dots: inout UnsafeMutableBufferPointer<UInt8>) -> Void in
            for y in 0..<height {
                let down = place(y, cell: cell, count: rows)
                let line = (0..<columns).map { (column: Int) -> Float in
                    between(paper[down.low * columns + column], paper[down.high * columns + column], down.share)
                }
                for x in 0..<width {
                    let at = across[x]
                    let light = max(between(line[at.low], line[at.high], at.share), darkest)
                    let dot = Float(dots[y * width + x]) * white / light
                    dots[y * width + x] = UInt8(min(dot, 255))
                }
            }
        }
        return result
    }

    /// How bright the paper is in each cell: brighter than most of its dots, because the ink covers only a small part
    private static func paperLight(_ gray: [UInt8], width: Int, height: Int, cell: Int, columns: Int, rows: Int) -> [Float] {
        gray.withUnsafeBufferPointer { dots in
            (0..<rows * columns).map { index in
                var counts = [Int](repeating: 0, count: 256)
                let (left, top) = (index % columns * cell, index / columns * cell)
                let (right, bottom) = (min(left + cell, width), min(top + cell, height))
                for y in top..<bottom { for x in left..<right { counts[Int(dots[y * width + x])] += 1 } }
                var brighter = Int(Float((right - left) * (bottom - top)) * brightShare)
                var value = 255
                while value > 0, brighter >= counts[value] { brighter -= counts[value]; value -= 1 }
                return Float(value)
            }
        }
    }

    /// A cell full of ink, a heading or a drawing takes the light of its neighbours
    private static func smoothed(_ light: [Float], columns: Int, rows: Int) -> [Float] {
        light.indices.map { index in
            let (x, y) = (index % columns, index / columns)
            let near = (max(y - 1, 0)...min(y + 1, rows - 1)).flatMap { row in
                (max(x - 1, 0)...min(x + 1, columns - 1)).map { light[row * columns + $0] }
            }.sorted()
            return near[near.count / 2]
        }
    }

    private static func between(_ low: Float, _ high: Float, _ share: Float) -> Float { low + (high - low) * share }

    private static func place(_ dot: Int, cell: Int, count: Int) -> (low: Int, high: Int, share: Float) {
        let position = min(max((Float(dot) + 0.5) / Float(cell) - 0.5, 0), Float(count - 1))
        let low = Int(position)
        return (low, min(low + 1, count - 1), position - Float(low))
    }

    private static let cellsAlong = 40
    private static let smallestCell = 16
    private static let brightShare: Float = 0.1
    /// Paper becomes this bright
    private static let white: Float = 240
    /// Darker than this is no paper in a shadow but the room around the book; it is not pulled up any further
    private static let darkest: Float = 45
}

import UIKit
import Vision

/// Prepares a picture of the glasses for reading: the book is cut out and enlarged, on the iPhone, before it goes to Claude.
/// The book is only a small part of what the glasses see, and small print is read far better when it is larger.
enum ReadingPhoto {
    struct Prepared {
        /// A JPEG; the picture as it came when it cannot be opened
        let page: Data
        /// The fold between the pages once more, stretched; empty for a single page or a coarse picture
        let fold: [Data]
        /// The text goes on beyond these edges of the picture
        var cutEdges: Set<ReadingEdge> = []
    }

    static func prepared(_ data: Data, evensLight: Bool) async -> Prepared {
        await Task.detached(priority: .userInitiated) { prepare(data, evensLight) }.value
    }

    /// The whole picture, small enough for the conversation and large enough to see where the page ends
    static func shown(_ data: Data) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
            let scale = min(shownEdge / max(image.size.width, image.size.height), 1)
            return drawn(image, CGRect(x: 0, y: 0, width: 1, height: 1), size: CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded()))
        }.value
    }
    private static let shownEdge: CGFloat = 1600

    /// For the line in the conversation: how large the picture came
    static func size(_ data: Data) -> String {
        UIImage(data: data).map { "\(Int($0.size.width))×\(Int($0.size.height))" } ?? "?"
    }

    private static let quality: CGFloat = 0.85

    /// A video frame has too few dots at the fold: stretching it shows nothing more
    private static let foldPixels: CGFloat = 4_000_000

    private static func prepare(_ data: Data, _ evensLight: Bool) -> Prepared {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return Prepared(page: data, fold: []) }
        // Lines in a shadow are overlooked, and the book would be cut off there: looked for once more on the evenly lit picture
        let lines = textLines(VNImageRequestHandler(data: data)) + (evensLight ? linesInShadow(image) : [])
        let found = ReadingPlanner.bookArea(lines: lines)
        let area = found ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let part = CGSize(width: area.width * image.size.width, height: area.height * image.size.height)
        let scale = ReadingPlanner.enlargement(width: part.width, height: part.height)
        func cut(_ part: CGRect, _ size: CGSize) -> Data {
            (evensLight ? evened(image, part, size: size)?.jpegData(compressionQuality: quality) : nil) ?? drawn(image, part, size: size)
        }
        let page = cut(area, CGSize(width: (part.width * scale).rounded(), height: (part.height * scale).rounded()))
        let folds = found != nil && image.size.width * image.size.height >= foldPixels
            ? ReadingPlanner.foldParts(lines: lines, area: area, aspect: image.size.width / image.size.height) : []
        return Prepared(page: page, fold: folds.map { cut($0, ReadingPlanner.foldSize) },
                        cutEdges: found == nil ? [] : ReadingPlanner.cutEdges(lines: lines, area: area))
    }

    /// - Parameter part: of the picture, from 0 to 1; it fills the canvas, stretched if the shapes differ
    private static func drawn(_ image: UIImage, _ part: CGRect, size: CGSize) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        // The whole picture is drawn enlarged and shifted, so that only this part falls on the canvas
        let whole = CGSize(width: size.width / part.width, height: size.height / part.height)
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { context in
            context.cgContext.interpolationQuality = .high
            image.draw(in: CGRect(x: -part.minX * whole.width, y: -part.minY * whole.height, width: whole.width, height: whole.height))
        }
    }

    /// The same part without its shadows, in shades of gray; nil when there is no memory for it
    private static func evened(_ image: UIImage, _ part: CGRect, size: CGSize) -> UIImage? {
        let (width, height) = (Int(size.width), Int(size.height))
        guard width > 0, height > 0 else { return nil }
        var dots = [UInt8](repeating: 255, count: width * height)
        let isDrawn = dots.withUnsafeMutableBytes { memory -> Bool in
            guard let context = CGContext(data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .high
            // UIKit counts from the top; it also turns the picture upright
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            let whole = CGSize(width: size.width / part.width, height: size.height / part.height)
            image.draw(in: CGRect(x: -part.minX * whole.width, y: -part.minY * whole.height, width: whole.width, height: whole.height))
            UIGraphicsPopContext()
            return true
        }
        guard isDrawn, let provider = CGDataProvider(data: Data(EvenLight.evened(dots, width: width, height: height)) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider, decode: nil, shouldInterpolate: true,
                       intent: .defaultIntent).map { UIImage(cgImage: $0) }
    }

    /// Large enough to find lines of print, small enough to be quick
    private static let searchEdge: CGFloat = 2000

    private static func linesInShadow(_ image: UIImage) -> [CGRect] {
        let scale = min(searchEdge / max(image.size.width, image.size.height), 1)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        guard let picture = evened(image, CGRect(x: 0, y: 0, width: 1, height: 1), size: size)?.cgImage else { return [] }
        return textLines(VNImageRequestHandler(cgImage: picture))
    }

    /// Where lines of text are, from 0 to 1 with the origin at the top left (Vision counts from the bottom left)
    private static func textLines(_ handler: VNImageRequestHandler) -> [CGRect] {
        let request = VNDetectTextRectanglesRequest()
        // iOS refuses the graphics chip to an app behind a locked screen; without the lines the whole room would be sent
        // and the print would be half as large
        request.usesCPUOnly = true
        // Made from the file, it turns the picture upright by itself
        try? handler.perform([request])
        return (request.results ?? []).map {
            let box = $0.boundingBox
            return CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
    }
}

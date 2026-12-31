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
    }

    static func prepared(_ data: Data) async -> Prepared {
        await Task.detached(priority: .userInitiated) { prepare(data) }.value
    }

    /// For the line in the conversation: how large the picture came
    static func size(_ data: Data) -> String {
        UIImage(data: data).map { "\(Int($0.size.width))×\(Int($0.size.height))" } ?? "?"
    }

    private static let quality: CGFloat = 0.85

    /// A video frame has too few dots at the fold: stretching it shows nothing more
    private static let foldPixels: CGFloat = 4_000_000

    private static func prepare(_ data: Data) -> Prepared {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return Prepared(page: data, fold: []) }
        let lines = textLines(data)
        let found = ReadingPlanner.bookArea(lines: lines)
        let area = found ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let part = CGSize(width: area.width * image.size.width, height: area.height * image.size.height)
        let scale = ReadingPlanner.enlargement(width: part.width, height: part.height)
        let page = drawn(image, area, size: CGSize(width: (part.width * scale).rounded(), height: (part.height * scale).rounded()))
        let folds = found != nil && image.size.width * image.size.height >= foldPixels
            ? ReadingPlanner.foldParts(lines: lines, area: area, aspect: image.size.width / image.size.height) : []
        return Prepared(page: page, fold: folds.map { drawn(image, $0, size: ReadingPlanner.foldSize) })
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

    /// Where lines of text are, from 0 to 1 with the origin at the top left (Vision counts from the bottom left)
    private static func textLines(_ data: Data) -> [CGRect] {
        let request = VNDetectTextRectanglesRequest()
        // iOS refuses the graphics chip to an app behind a locked screen; without the lines the whole room would be sent
        // and the print would be half as large
        request.usesCPUOnly = true
        // Made from the file, it turns the picture upright by itself
        try? VNImageRequestHandler(data: data).perform([request])
        return (request.results ?? []).map {
            let box = $0.boundingBox
            return CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        }
    }
}

import UIKit
import Vision

/// Prepares a picture of the glasses for reading: the book is cut out and enlarged, on the iPhone, before it goes to Claude.
/// The book is only a small part of what the glasses see, and small print is read far better when it is larger.
enum ReadingPhoto {
    /// - Returns: a JPEG; the picture as it came when it cannot be opened
    static func prepared(_ data: Data) async -> Data {
        await Task.detached(priority: .userInitiated) { prepare(data) }.value
    }

    /// For the line in the conversation: how large the picture came
    static func size(_ data: Data) -> String {
        UIImage(data: data).map { "\(Int($0.size.width))×\(Int($0.size.height))" } ?? "?"
    }

    private static let quality: CGFloat = 0.85

    private static func prepare(_ data: Data) -> Data {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return data }
        let area = ReadingPlanner.bookArea(lines: textLines(data)) ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let part = CGSize(width: area.width * image.size.width, height: area.height * image.size.height)
        let scale = ReadingPlanner.enlargement(width: part.width, height: part.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: (part.width * scale).rounded(), height: (part.height * scale).rounded())
        // The whole picture is drawn enlarged and shifted, so that only the book falls on the canvas
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { context in
            context.cgContext.interpolationQuality = .high
            image.draw(in: CGRect(x: -area.minX * image.size.width * scale, y: -area.minY * image.size.height * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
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

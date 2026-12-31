import ImageIO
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

    static func prepared(_ data: Data, evensLight: Bool) async -> Prepared {
        await Task.detached(priority: .userInitiated) { prepare(data, evensLight) }.value
    }

    /// A picture that lies on its side is put upright. Only a note in the file is changed, not a single dot
    /// - Parameter known: how the last ones had to be turned
    /// - Returns: nil when it is upright already; `sure` = seen by the letters
    static func upright(_ data: Data, known: ReadingTurn?) async -> (picture: Data, turn: ReadingTurn, sure: Bool)? {
        await Task.detached(priority: .userInitiated) { () -> (picture: Data, turn: ReadingTurn, sure: Bool)? in
            guard let image = UIImage(data: data), ReadingTurn.isNeeded(width: image.size.width, height: image.size.height) else { return nil }
            let seen = known == nil ? ReadingTurn.best(legible(image)) : nil
            let turn = known ?? seen ?? .usual
            return (turned(data, turn) ?? data, turn, known != nil || seen != nil)
        }.value
    }

    /// Small enough that three looks at it do not cost long
    private static let turnEdge: CGFloat = 2000

    private static func legible(_ image: UIImage) -> [ReadingTurn: Double] {
        let scale = min(turnEdge / max(image.size.width, image.size.height), 1)
        let small = drawn(image, CGRect(x: 0, y: 0, width: 1, height: 1),
                          size: CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded()))
        return Dictionary(uniqueKeysWithValues: ReadingTurn.allCases.map { turn in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ko-KR"]
            request.usesLanguageCorrection = false
            request.usesCPUOnly = true // behind a locked screen iOS refuses the graphics chip
            try? VNImageRequestHandler(data: small, orientation: CGImagePropertyOrientation(rawValue: UInt32(turn.rawValue)) ?? .up).perform([request])
            let weight = (request.results ?? []).compactMap { $0.topCandidates(1).first }
                .reduce(0.0) { $0 + ReadingTurn.weight($1.string, confidence: Double($1.confidence)) }
            return (turn, weight)
        })
    }

    private static func turned(_ data: Data, _ turn: ReadingTurn) -> Data? {
        guard turn != .upright, let source = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(source) else { return nil }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, type, 1, nil) else { return nil }
        let options = [kCGImageDestinationOrientation: turn.rawValue] as CFDictionary
        if CGImageDestinationCopyImageSource(destination, source, options, nil) { return result as Data }
        // The note cannot be written into this file: drawn anew
        guard let picture = UIImage(data: data)?.cgImage else { return nil }
        let orientation: UIImage.Orientation = turn == .right ? .right : .left
        let image = UIImage(cgImage: picture, scale: 1, orientation: orientation)
        return drawn(image, CGRect(x: 0, y: 0, width: 1, height: 1), size: image.size)
    }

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
        return Prepared(page: page, fold: folds.map { cut($0, ReadingPlanner.foldSize) })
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

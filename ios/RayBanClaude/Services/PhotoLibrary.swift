import Photos
import UIKit

/// Photos the user already has on the iPhone: the latest one by voice ("사진첩 최근 사진 봐 줘"),
/// or the ones picked on the screen. Read only when asked; nothing is kept by the app.
enum PhotoLibrary {
    /// Long edge sent to Claude – larger brings no gain in reading, only cost
    static let maxEdge: CGFloat = 1568
    private static let jpegQuality: CGFloat = 0.85

    private static let libraryPhrases = [
        "사진첩", "앨범", "갤러리", "최근 사진", "마지막 사진", "저장된 사진", "아이폰 사진", "휴대폰 사진", "핸드폰 사진",
        "photo library", "camera roll", "latest photo", "last photo",
    ]
    private static let screenshotPhrases = ["스크린샷", "스크린 샷", "화면 캡처", "캡처한", "캡처 화면", "screenshot"]

    static func asksForScreenshot(_ text: String) -> Bool {
        let lowered = text.lowercased()
        return screenshotPhrases.contains { lowered.contains($0) }
    }

    /// "사진첩 최근 사진 봐 줘", "마지막 스크린샷 설명해 줘" – a saved picture is meant, not a new photo
    static func asksForLatest(_ text: String) -> Bool {
        let lowered = text.lowercased()
        return asksForScreenshot(text) || libraryPhrases.contains { lowered.contains($0) }
    }

    /// The most recent picture (or screenshot) as JPEG; nil without access or without pictures
    static func latest(screenshotsOnly: Bool) async -> Data? {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard status == .authorized || status == .limited else { return nil }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1
        if screenshotsOnly {
            options.predicate = NSPredicate(format: "(mediaSubtypes & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        }
        guard let asset = PHAsset.fetchAssets(with: .image, options: options).firstObject else { return nil }
        let request = PHImageRequestOptions()
        request.deliveryMode = .highQualityFormat // exactly one answer
        request.isNetworkAccessAllowed = true // the original may live in iCloud
        let data: Data? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: request) { data, _, _, _ in
                continuation.resume(returning: data)
            }
        }
        return data.flatMap(jpeg)
    }

    /// Any picture format (HEIC, PNG) as an upright JPEG of sensible size
    static func jpeg(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longEdge = max(image.size.width, image.size.height)
        guard longEdge > 0 else { return nil }
        let scale = min(1, maxEdge / longEdge)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return drawn.jpegData(compressionQuality: jpegQuality)
    }
}

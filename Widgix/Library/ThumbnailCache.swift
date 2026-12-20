import AppKit
import Photos

/// Miniaturas de la biblioteca para las portadas de los álbumes y el abanico de fotos.
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private let cache = NSCache<NSString, NSImage>()
    private let manager = PHCachingImageManager()

    func image(assetID: String, side: CGFloat) async -> NSImage? {
        let key = "\(assetID)#\(Int(side))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [assetID], options: nil).firstObject else { return nil }

        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        let image: NSImage? = await withCheckedContinuation { continuation in
            manager.requestImage(for: asset, targetSize: CGSize(width: side, height: side),
                                 contentMode: .aspectFill, options: options) { image, _ in
                continuation.resume(returning: image)
            }
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }
}

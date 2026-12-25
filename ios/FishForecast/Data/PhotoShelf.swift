import ImageIO
import UIKit

/// The photographs of the places, made for the screen: read from the file, cropped round their focus and
/// drawn at the size they are shown, all away from the main thread, so a place slides in without waiting for
/// its picture. The last few stay in memory: a place opened again has its picture in its first frame.
@MainActor
final class PhotoShelf {
    private let service: ForecastService
    private let kept: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 6            // some 5 MB each
        return cache
    }()

    init(service: ForecastService) {
        self.service = service
    }

    /// The picture of a place, when it has been made already.
    func ready(_ id: String) -> UIImage? { kept.object(forKey: id as NSString) }

    /// The picture of a place at a size in points. Nothing without a connection when the phone has no copy yet.
    func picture(_ id: String, _ photo: AboutPhoto, size: CGSize, scale: CGFloat) async -> UIImage? {
        if let made = ready(id) { return made }
        guard size.width > 0, size.height > 0, let file = await service.photo(id),
              let picture = await Self.draw(file, focus: CGPoint(x: photo.x / 100, y: photo.y / 100), size: size, scale: scale) else { return nil }
        kept.setObject(picture, forKey: id as NSString)
        return picture
    }

    /// The part of the picture that fills `size`, as the page's `object-position` would crop it: the point at
    /// `focus` (shares of the picture) stays at that share of the frame.
    @concurrent
    nonisolated static func draw(_ file: URL, focus: CGPoint, size: CGSize, scale: CGFloat) async -> UIImage? {
        Trace.time("photo \(file.lastPathComponent)") {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let wide = facts[kCGImagePropertyPixelWidth] as? CGFloat, let high = facts[kCGImagePropertyPixelHeight] as? CGFloat,
                  wide > 0, high > 0 else { return nil }
            let frame = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
            let grown = max(frame.width / wide, frame.height / high)
            let whole = CGSize(width: wide * grown, height: high * grown)
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceShouldCacheImmediately: true,
                                            kCGImageSourceThumbnailMaxPixelSize: max(whole.width, whole.height).rounded(.up)]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: Int(frame.width), height: Int(frame.height), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                          bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            context.interpolationQuality = .high
            // the context counts its rows from the foot of the picture
            context.draw(image, in: CGRect(x: (frame.width - whole.width) * focus.x, y: (frame.height - whole.height) * (1 - focus.y),
                                           width: whole.width, height: whole.height))
            return context.makeImage().map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
        }
    }
}

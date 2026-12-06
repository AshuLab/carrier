import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// What a picture becomes before it goes to the host as a project's icon (`setProjectIconImage`): the host keeps at most `ProjectIconImage.maxBytes` (32 KiB) of PNG or JPEG, so the app makes the picture small
// and re-encodes it, a PNG first (it keeps transparency) and a JPEG when no PNG of any size tried fits.

extension ProjectIconImage {
    /// The longest side of each size tried, biggest first: an icon is drawn at 128 pixels at most.
    static let sides = [128, 96, 64, 48]

    /// `source` scaled down and encoded so that it fits the host's limit: the first PNG that does, else the first JPEG (on white, as a JPEG has no transparency, at a lower quality for each smaller size).
    /// Throws `ProjectIconStoreError.tooDetailed` when none does, and `encodingFailed` when the image cannot be encoded at all.
    public static func fitting(_ source: CGImage, limit: Int = maxBytes) throws -> ProjectIconImage {
        for side in sides {
            let data = try ProjectIconStore.pngData(from: source, maxPixelSize: side)
            if data.count <= limit { return ProjectIconImage(mime: .png, data: data) }
        }
        for (side, quality) in zip(sides, [0.8, 0.7, 0.6, 0.5]) {
            let data = try jpegData(from: source, maxPixelSize: side, quality: quality)
            if data.count <= limit { return ProjectIconImage(mime: .jpeg, data: data) }
        }
        throw ProjectIconStoreError.tooDetailed
    }

    /// The image at `url`, read as ImageIO reads it, made to fit; `unreadableImage` for a file that is not an image.
    public static func fitting(contentsOf url: URL, limit: Int = maxBytes) throws -> ProjectIconImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { throw ProjectIconStoreError.unreadableImage }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: sides[0]]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw ProjectIconStoreError.unreadableImage }
        return try fitting(image, limit: limit)
    }

    /// `image` scaled to at most `maxPixelSize` on its longest side, flattened on white and encoded as a JPEG.
    private static func jpegData(from image: CGImage, maxPixelSize: Int, quality: Double) throws -> Data {
        let scale = min(1, Double(maxPixelSize) / Double(max(image.width, image.height)))
        let width = max(1, Int((Double(image.width) * scale).rounded())), height = max(1, Int((Double(image.height) * scale).rounded()))
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw ProjectIconStoreError.encodingFailed
        }
        context.interpolationQuality = .high
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let flat = context.makeImage() else { throw ProjectIconStoreError.encodingFailed }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { throw ProjectIconStoreError.encodingFailed }
        CGImageDestinationAddImage(destination, flat, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ProjectIconStoreError.encodingFailed }
        return data as Data
    }
}

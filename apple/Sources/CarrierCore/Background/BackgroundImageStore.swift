import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Why an image could not become the window background.
public enum BackgroundImageError: Error, Equatable, Sendable {
    /// Expected: the file cannot be opened or read.
    case unreadable
    /// Expected: the file is over `BackgroundImageStore.maxBytes`.
    case tooLarge
    /// Expected: the bytes are not an image the system decodes, whatever the name says.
    case notAnImage
    /// Unexpected: the copy could not be encoded or written (disk, permissions). The reason is also logged.
    case storageFailed(String)

    /// What the person reads, in the language of `bundle` and `locale`.
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .unreadable: Copy.appearanceBackgroundUnreadable(bundle: bundle, locale: locale)
        case .tooLarge: Copy.appearanceBackgroundTooLarge(megabytes: BackgroundImageStore.maxBytes / (1024 * 1024), bundle: bundle, locale: locale)
        case .notAnImage: Copy.appearanceBackgroundNotAnImage(bundle: bundle, locale: locale)
        case .storageFailed(let reason): Copy.appearanceBackgroundNotSaved(reason: reason, bundle: bundle, locale: locale)
        }
    }
}

/// Keeps the one image chosen as the window background in `<carrierFolder>/app/backgrounds/`: a reduced copy under a random name, so the
/// original can move or go and nothing the person typed or picked is ever a path. The name returned is what `appearance.background.image` stores.
public struct BackgroundImageStore: Sendable, Equatable {
    /// The biggest file taken, read from disk once.
    public static let maxBytes = 40 * 1024 * 1024
    /// The longest side a stored copy keeps; a smaller image is not enlarged.
    public static let maxPixelSize = 3840

    /// A copy is always a JPEG (a photo or a wallpaper keeps its look and stays small), so this is the only extension a stored name may have.
    private static let fileExtension = "jpg"
    private static let jpegQuality = 0.9

    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    public init(folder: String) {
        self.init(directory: URL(fileURLWithPath: CarrierPlaces(folder: folder).backgrounds, isDirectory: true))
    }

    /// The copy named `fileName` when it is a name this store wrote and the file is there; nil for anything else (empty, a path, another extension).
    public func fileURL(for fileName: String?, fileManager: FileManager = .default) -> URL? {
        guard let url = url(for: fileName) else { return nil }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue == false else { return nil }
        return url
    }

    /// Reads `sourceURL`, reduces it to at most `maxPixelSize` on its longest side, writes it under a random name, removes `previous` and returns the new name.
    /// Nothing is written, and `previous` stays, when the image is refused.
    @discardableResult
    public func save(from sourceURL: URL, replacing previous: String? = nil, fileManager: FileManager = .default) throws -> String {
        let data = try Self.jpeg(of: try Self.opaque(try Self.reduced(try Self.read(sourceURL))))
        let name = "\(UUID().uuidString.lowercased()).\(Self.fileExtension)"
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: directory.appendingPathComponent(name, isDirectory: false), options: .atomic)
        } catch {
            NSLog("Carrier: the background image could not be written: %@", String(describing: error))
            throw BackgroundImageError.storageFailed(String(describing: error))
        }
        delete(previous, fileManager: fileManager)
        return name
    }

    /// Removes the copy named `fileName`; a name this store did not write and a copy that is already gone are ignored.
    public func delete(_ fileName: String?, fileManager: FileManager = .default) {
        guard let url = url(for: fileName) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            return
        } catch {
            NSLog("Carrier: the background image %@ could not be removed: %@", url.lastPathComponent, String(describing: error))
        }
    }

    /// The path of a stored name: a lower-case UUID and the extension of a copy, so no input can name another file or leave the folder.
    private func url(for fileName: String?) -> URL? {
        guard let fileName else { return nil }
        let parts = fileName.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[1] == Self.fileExtension,
            UUID(uuidString: String(parts[0])) != nil, parts[0] == parts[0].lowercased()
        else { return nil }
        return directory.appendingPathComponent(fileName, isDirectory: false)
    }

    /// The file's bytes, read once and one past the limit, so a file that is too long is refused without being loaded and the path is not used again.
    private static func read(_ url: URL) throws -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url), let bytes = try? handle.read(upToCount: maxBytes + 1), bytes.isEmpty == false else {
            throw BackgroundImageError.unreadable
        }
        try? handle.close()
        guard bytes.count <= maxBytes else { throw BackgroundImageError.tooLarge }
        return bytes
    }

    private static func reduced(_ bytes: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil), CGImageSourceGetCount(source) > 0,
            let type = CGImageSourceGetType(source).flatMap({ UTType($0 as String) }), type.conforms(to: .image)
        else { throw BackgroundImageError.notAnImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw BackgroundImageError.notAnImage }
        return image
    }

    /// The image drawn over white when it has transparency, since JPEG has none; one that is opaque is returned as it is.
    private static func opaque(_ image: CGImage) throws -> CGImage {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return image
        default: break
        }
        guard let context = CGContext(
            data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw failed("no bitmap of \(image.width) x \(image.height) pixels") }
        let area = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(area)
        context.draw(image, in: area)
        guard let flat = context.makeImage() else { throw failed("the bitmap could not be read back") }
        return flat
    }

    private static func jpeg(of image: CGImage) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw failed("no JPEG encoder")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw failed("encoding as JPEG failed") }
        return data as Data
    }

    private static func failed(_ reason: String) -> BackgroundImageError {
        NSLog("Carrier: the background image could not be made: %@", reason)
        return .storageFailed(reason)
    }
}

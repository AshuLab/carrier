import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Errors returned when saving a chosen image into the app's `project-icons` folder.
public enum ProjectIconStoreError: Error, LocalizedError, Equatable, Sendable {
    case unreadableImage
    case encodingFailed
    /// An upload whose bytes are not a PNG, JPEG, SVG or WebP, whatever its name says.
    case unsupportedType
    /// An upload over the store's size limit.
    case tooLarge

    public var errorDescription: String? { words() }

    /// What the person reads, in the language of `bundle` and `locale`.
    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .unreadableImage: Copy.projectsImageUnreadable(bundle: bundle, locale: locale)
        case .encodingFailed: Copy.projectsImageNotPng(bundle: bundle, locale: locale)
        case .unsupportedType: Copy.terminalIconNotAllowed(bundle: bundle, locale: locale)
        case .tooLarge: Copy.terminalIconTooLarge(bundle: bundle, locale: locale)
        }
    }
}

/// Manages the copied, reduced PNGs for project icons inside `<carrierFolder>/app/project-icons/` (docs/specs/projects.md, ADR 0041), and with
/// another folder, size and `Upload` rule the ones of the terminal list (`app/terminal-icons/`, ADR 0061).
public struct ProjectIconStore: Sendable, Equatable {
    public static let maxPixelSize: Int = 256

    /// What an upload must be to be kept: at most `maxBytes` long and, by its bytes and not its name, one of `types`.
    public struct Upload: Sendable, Equatable {
        public let maxBytes: Int
        public let types: [UTType]
    }

    public let directory: URL
    /// The longest side a stored image keeps.
    public let pixelSize: Int
    /// nil takes any image ImageIO reads, as project icons do.
    public let upload: Upload?
    /// What draws an SVG upload, which only the machine can; without it an SVG is unreadable.
    public let svg: (any SVGRasteriser)?

    public init(directory: URL, pixelSize: Int = maxPixelSize, upload: Upload? = nil, svg: (any SVGRasteriser)? = nil) {
        self.directory = directory
        self.pixelSize = pixelSize
        self.upload = upload
        self.svg = svg
    }

    /// The same folder, size and rule: what draws an SVG is not part of what a store is.
    public static func == (lhs: ProjectIconStore, rhs: ProjectIconStore) -> Bool {
        lhs.directory == rhs.directory && lhs.pixelSize == rhs.pixelSize && lhs.upload == rhs.upload
    }

    public init(folder: String) {
        self.init(directory: URL(fileURLWithPath: CarrierPlaces(folder: folder).projectIcons, isDirectory: true))
    }

    public static func current() -> ProjectIconStore {
        ProjectIconStore(folder: currentCarrierFolder())
    }

    /// The terminal list's icons: PNG, JPEG, SVG or WebP up to 1 MB, scaled to 64 px.
    public static func terminalIcons(folder: String, svg: (any SVGRasteriser)? = nil) -> ProjectIconStore {
        ProjectIconStore(
            directory: URL(fileURLWithPath: CarrierPlaces(folder: folder).terminalIcons, isDirectory: true), pixelSize: 64,
            upload: Upload(maxBytes: 1_048_576, types: [.png, .jpeg, .svg, .webP]), svg: svg)
    }

    /// Whether `fileName` is a plain name in a folder: not empty, no separator, not `.` or `..`.
    public static func isPlainFileName(_ fileName: String?) -> Bool {
        guard let fileName, fileName.isEmpty == false else { return false }
        guard fileName != ".", fileName != "..", fileName.contains("/") == false, fileName.contains("\\") == false else { return false }
        return (fileName as NSString).lastPathComponent == fileName
    }

    /// URL inside the store's folder for `fileName`, or nil when `fileName` is empty or tries to leave the folder.
    public func fileURL(for fileName: String?) -> URL? {
        guard let fileName, Self.isPlainFileName(fileName) else { return nil }
        let candidate = directory.appendingPathComponent(fileName, isDirectory: false)
        guard candidate.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else { return nil }
        return candidate
    }

    /// URL for `fileName` only when that regular file exists on disk; nil when missing or invalid.
    public func existingURL(for fileName: String?, fileManager: FileManager = .default) -> URL? {
        guard let url = fileURL(for: fileName) else { return nil }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue == false else { return nil }
        return url
    }

    /// Reads `sourceURL`, scales it down to at most `maxPixelSize` on its longest side, writes a PNG with a random name into `project-icons`,
    /// deletes `previous` if given, and returns the new file name.
    @discardableResult
    public func save(from sourceURL: URL, replacing previous: String? = nil, fileManager: FileManager = .default) throws -> String {
        guard let upload else {
            return try writePNG(try Self.pngData(from: sourceURL, maxPixelSize: pixelSize), replacing: previous, fileManager: fileManager)
        }
        // one read, one byte past the limit, so a file that is too long is refused without being loaded and nothing is read from the path again
        let bytes = try Self.read(sourceURL, limit: upload.maxBytes)
        guard let type = Self.sniffedType(bytes), upload.types.contains(type) else { throw ProjectIconStoreError.unsupportedType }
        let image = type == .svg ? try rasterised(svg: bytes) : try Self.thumbnail(of: bytes, maxPixelSize: pixelSize)
        return try writePNG(try Self.pngData(from: image, maxPixelSize: pixelSize), replacing: previous, fileManager: fileManager)
    }

    /// Scales `image` down to at most `maxPixelSize` on its longest side, writes a PNG with a random name into `project-icons`, deletes
    /// `previous` if given, and returns the new file name.
    @discardableResult
    public func save(cgImage image: CGImage, replacing previous: String? = nil, fileManager: FileManager = .default) throws -> String {
        let data = try Self.pngData(from: image, maxPixelSize: pixelSize)
        return try writePNG(data, replacing: previous, fileManager: fileManager)
    }

    /// Removes the copied image named `fileName` if it is inside `project-icons`; a missing file is ignored.
    public func delete(_ fileName: String?, fileManager: FileManager = .default) {
        guard let url = fileURL(for: fileName) else { return }
        try? fileManager.removeItem(at: url)
    }

    /// Returns whether ImageIO recognizes `sourceURL` as a readable image.
    public static func canRead(_ sourceURL: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else { return false }
        return CGImageSourceGetCount(source) > 0
    }

    /// Encodes the image at `sourceURL` as PNG bytes with its longest side at most `maxPixelSize` pixels.
    public static func pngData(from sourceURL: URL, maxPixelSize: Int = maxPixelSize) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else { throw ProjectIconStoreError.unreadableImage }
        return try pngData(from: thumbnail(of: source, maxPixelSize: maxPixelSize), maxPixelSize: maxPixelSize)
    }

    private static func thumbnail(of bytes: Data, maxPixelSize: Int) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { throw ProjectIconStoreError.unreadableImage }
        return try thumbnail(of: source, maxPixelSize: maxPixelSize)
    }

    private static func thumbnail(of source: CGImageSource, maxPixelSize: Int) throws -> CGImage {
        guard CGImageSourceGetCount(source) > 0 else { throw ProjectIconStoreError.unreadableImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw ProjectIconStoreError.unreadableImage }
        return image
    }

    /// The file's first `limit` bytes, or `tooLarge` when it has more: it is read once and the path is not used again.
    private static func read(_ url: URL, limit: Int) throws -> Data {
        guard let handle = try? FileHandle(forReadingFrom: url), let bytes = try? handle.read(upToCount: limit + 1), bytes.isEmpty == false else {
            throw ProjectIconStoreError.unreadableImage
        }
        try? handle.close()
        guard bytes.count <= limit else { throw ProjectIconStoreError.tooLarge }
        return bytes
    }

    /// What the bytes are, by their signature and not by any name: PNG, JPEG, WebP or an SVG (text with an `<svg` in its first 4 KB).
    private static func sniffedType(_ bytes: Data) -> UTType? {
        let head = [UInt8](bytes.prefix(12))
        if head.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .png }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) { return .jpeg }
        if head.count == 12, head.starts(with: Array("RIFF".utf8)), Array(head[8...]) == Array("WEBP".utf8) { return .webP }
        if String(decoding: bytes.prefix(4096), as: UTF8.self).contains("<svg") { return .svg }
        return nil
    }

    /// SVG does not decode through ImageIO, so the store's rasteriser draws it; with none, an SVG is unreadable.
    private func rasterised(svg bytes: Data) throws -> CGImage {
        guard let svg else { throw ProjectIconStoreError.unreadableImage }
        return try svg.rasterise(svg: bytes, pixelSize: pixelSize)
    }

    /// Encodes `image` as PNG bytes with its longest side at most `maxPixelSize` pixels.
    public static func pngData(from image: CGImage, maxPixelSize: Int = maxPixelSize) throws -> Data {
        let scaled = try downscaled(image, maxPixelSize: maxPixelSize)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw ProjectIconStoreError.encodingFailed
        }
        CGImageDestinationAddImage(destination, scaled, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw ProjectIconStoreError.encodingFailed
        }
        return data as Data
    }

    private func writePNG(_ data: Data, replacing previous: String?, fileManager: FileManager) throws -> String {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = "\(UUID().uuidString.lowercased()).png"
        guard let destination = fileURL(for: fileName) else { throw ProjectIconStoreError.encodingFailed }
        try data.write(to: destination, options: .atomic)
        if let previous, previous != fileName { delete(previous, fileManager: fileManager) }
        return fileName
    }

    private static func downscaled(_ image: CGImage, maxPixelSize: Int) throws -> CGImage {
        let width = image.width, height = image.height
        guard maxPixelSize > 0, width > maxPixelSize || height > maxPixelSize else { return image }
        let scale = Double(maxPixelSize) / Double(max(width, height))
        let targetWidth = max(1, Int((Double(width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(height) * scale).rounded()))
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: targetWidth,
            height: targetHeight,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw ProjectIconStoreError.encodingFailed
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let result = context.makeImage() else { throw ProjectIconStoreError.encodingFailed }
        return result
    }
}

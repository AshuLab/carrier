import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CarrierCore

private func temporaryFolder() throws -> URL {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-background-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// A solid image of `width` x `height` written to `url` as `type`; `alpha` below 1 makes it translucent.
private func writeImage(to url: URL, width: Int, height: Int, type: UTType = .png, alpha: Double = 1) throws {
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.2 * alpha, green: 0.5 * alpha, blue: 0.8 * alpha, alpha: alpha)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
}

private func imageInfo(at url: URL) throws -> (width: Int, height: Int, type: String?) {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    return (
        try #require(properties[kCGImagePropertyPixelWidth] as? Int), try #require(properties[kCGImagePropertyPixelHeight] as? Int),
        CGImageSourceGetType(source) as String?)
}

@Suite struct BackgroundImageStoreTests {
    @Test func copiesAnImageAsAReducedJPEGUnderANameOfItsOwn() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(folder: carrier.path)
        let original = sources.appendingPathComponent("my holiday photo.png")
        try writeImage(to: original, width: 5000, height: 2500)

        let name = try store.save(from: original)
        #expect(name.hasSuffix(".jpg") && UUID(uuidString: String(name.dropLast(4))) != nil)
        #expect(name.contains("holiday") == false && name.contains("png") == false)

        let stored = try #require(store.fileURL(for: name))
        #expect(stored.deletingLastPathComponent().standardizedFileURL == URL(fileURLWithPath: CarrierPlaces(folder: carrier.path).backgrounds).standardizedFileURL)
        let info = try imageInfo(at: stored)
        #expect(info.width == 3840 && info.height == 1920 && info.type == UTType.jpeg.identifier)

        // the copy does not depend on the original
        try FileManager.default.removeItem(at: original)
        #expect(store.fileURL(for: name) == stored)
    }

    @Test func aSmallImageIsNotEnlargedAndATranslucentOneBecomesAnOpaqueJPEG() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let small = sources.appendingPathComponent("small.png"), faint = sources.appendingPathComponent("faint.png")
        try writeImage(to: small, width: 640, height: 480)
        try writeImage(to: faint, width: 64, height: 64, alpha: 0.2)

        let smallInfo = try imageInfo(at: try #require(store.fileURL(for: try store.save(from: small))))
        #expect(smallInfo.width == 640 && smallInfo.height == 480)
        let faintInfo = try imageInfo(at: try #require(store.fileURL(for: try store.save(from: faint))))
        #expect(faintInfo.type == UTType.jpeg.identifier)
    }

    @Test func replacingAndClearingRemoveThePreviousCopy() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let image = sources.appendingPathComponent("a.jpg")
        try writeImage(to: image, width: 200, height: 100, type: .jpeg)

        let first = try store.save(from: image)
        let second = try store.save(from: image, replacing: first)
        #expect(second != first && store.fileURL(for: first) == nil && store.fileURL(for: second) != nil)

        store.delete(second)
        #expect(store.fileURL(for: second) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: carrier.path) == [])
        store.delete(second)
        store.delete(nil)
    }

    @Test func aRefusedImageWritesNothingAndKeepsThePreviousCopy() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let image = sources.appendingPathComponent("a.png"), text = sources.appendingPathComponent("not-an-image.png")
        try writeImage(to: image, width: 100, height: 100)
        try Data("this is text, whatever the name says".utf8).write(to: text)
        let kept = try store.save(from: image)

        #expect(throws: BackgroundImageError.notAnImage) { try store.save(from: text, replacing: kept) }
        #expect(throws: BackgroundImageError.unreadable) { try store.save(from: sources.appendingPathComponent("missing.png"), replacing: kept) }
        #expect(throws: BackgroundImageError.unreadable) { try store.save(from: sources, replacing: kept) }
        #expect(store.fileURL(for: kept) != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: carrier.path) == [kept])
    }

    @Test func aFileOverTheLimitIsRefusedWithoutBeingDecoded() throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let big = sources.appendingPathComponent("big.png")
        try writeImage(to: big, width: 8, height: 8)
        let handle = try FileHandle(forWritingTo: big)
        try handle.truncate(atOffset: UInt64(BackgroundImageStore.maxBytes + 1))
        try handle.close()

        #expect(throws: BackgroundImageError.tooLarge) { try store.save(from: big) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: carrier.path) == [])
    }

    @Test func onlyANameTheStoreWroteResolvesOrIsRemoved() throws {
        let carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(directory: carrier)
        let sentinel = carrier.appendingPathComponent("projects.json")
        try Data("{}".utf8).write(to: sentinel)
        let forged = UUID().uuidString.lowercased() + ".jpg"
        try Data("x".utf8).write(to: carrier.appendingPathComponent(forged))

        #expect(store.fileURL(for: forged) != nil)
        for bad in ["", ".", "..", "projects.json", "../projects.json", "/etc/passwd", "sub/\(forged)", forged.uppercased(), forged.replacingOccurrences(of: ".jpg", with: ".png"), forged + ".jpg"] {
            #expect(store.fileURL(for: bad) == nil, Comment(rawValue: bad))
            store.delete(bad)
        }
        #expect(FileManager.default.fileExists(atPath: sentinel.path))
        #expect(store.fileURL(for: nil) == nil)
    }
}

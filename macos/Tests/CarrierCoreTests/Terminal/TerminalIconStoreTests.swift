import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import CarrierCore

// What the terminal list's icon store keeps (ADR 0061): PNG, JPEG, SVG or WebP by their bytes, up to 1 MB, scaled to 64 px, under a random name.

/// Draws any SVG as a 400 x 200 green image, the size of `svg` below: what `Carrier/Platform` does with AppKit, which `CarrierCore` cannot import.
private struct FakeSVGRasteriser: SVGRasteriser {
    func rasterise(svg: Data, pixelSize: Int) throws -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let context = try #require(CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0, green: 0.5, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        return try #require(context.makeImage())
    }
}

private struct Scratch {
    let root = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-terminal-icon-store-\(UUID().uuidString)", isDirectory: true)
    var store: ProjectIconStore { .terminalIcons(folder: root.path, svg: FakeSVGRasteriser()) }
    var stored: [String] { (try? FileManager.default.contentsOfDirectory(atPath: store.directory.path)) ?? [] }

    init() throws { try FileManager.default.createDirectory(at: root.appendingPathComponent("in"), withIntermediateDirectories: true) }
    func end() { try? FileManager.default.removeItem(at: root) }

    /// A file of `name` in the scratch input folder holding `data`.
    func file(_ name: String, _ data: Data) throws -> URL {
        let url = root.appendingPathComponent("in/" + name)
        try data.write(to: url)
        return url
    }
}

private func imageBytes(_ type: UTType, side: Int = 200) throws -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let context = try #require(CGContext(data: nil, width: side, height: side / 2, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
    let data = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

/// A 200 x 100 WebP, kept as bytes because ImageIO reads WebP but cannot write it.
private let webp = Data(base64Encoded: "UklGRiQAAABXRUJQVlA4TBcAAAAvx8AYAAdQwM6Uuf8BAEX6/18i+p8KBwA=")!

private let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="400" height="200" viewBox="0 0 400 200"><rect width="400" height="200" fill="green"/></svg>"#.utf8)

private func size(of url: URL) throws -> (width: Int, height: Int, type: String?) {
    let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    return (properties[kCGImagePropertyPixelWidth] as? Int ?? 0, properties[kCGImagePropertyPixelHeight] as? Int ?? 0, CGImageSourceGetType(source) as String?)
}

struct TerminalIconStoreTests {
    @Test(arguments: ["png", "jpeg", "svg", "webp"])
    func eachOfTheFourFormatsIsScaledTo64PixelsAndStoredAsAPngUnderARandomName(format: String) throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        let bytes: Data
        switch format {
        case "png": bytes = try imageBytes(.png)
        case "jpeg": bytes = try imageBytes(.jpeg)
        case "webp": bytes = webp
        default: bytes = svg
        }
        let name = try scratch.store.save(from: scratch.file("original.\(format)", bytes))
        #expect(name != "original.\(format)" && name.hasSuffix(".png"))
        let stored = try size(of: #require(scratch.store.existingURL(for: name)))
        #expect(stored.width == 64 && stored.height == 32 && stored.type == UTType.png.identifier)
        #expect(scratch.stored == [name])
    }

    @Test func anSvgWithNothingToDrawItIsUnreadableAndStoresNothing() throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        let bare = ProjectIconStore.terminalIcons(folder: scratch.root.path)
        #expect(throws: ProjectIconStoreError.unreadableImage) { try bare.save(from: scratch.file("a.svg", svg)) }
        #expect(scratch.stored.isEmpty)
    }

    @Test func theTypeIsReadFromTheBytesAndNotFromTheName() throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        // a PNG called .txt is kept; a text file and a GIF called .png are refused
        _ = try scratch.store.save(from: scratch.file("picture.txt", imageBytes(.png)))
        #expect(scratch.stored.count == 1)
        #expect(throws: ProjectIconStoreError.unsupportedType) { try scratch.store.save(from: scratch.file("notes.png", Data("just words".utf8))) }
        #expect(throws: ProjectIconStoreError.unsupportedType) { try scratch.store.save(from: scratch.file("anim.png", imageBytes(.gif))) }
        #expect(throws: ProjectIconStoreError.unsupportedType) { try scratch.store.save(from: scratch.file("page.svg", Data("<html></html>".utf8))) }
        #expect(scratch.stored.count == 1)
    }

    @Test func aFileOverOneMegabyteIsRefusedAndOneOfExactlyThatSizeIsNot() throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        let padding = Data(String(repeating: " ", count: 1_048_576).utf8)
        let fits = svg + padding.prefix(1_048_576 - svg.count)
        #expect(fits.count == 1_048_576)
        _ = try scratch.store.save(from: scratch.file("fits.svg", fits))
        #expect(scratch.stored.count == 1)
        #expect(throws: ProjectIconStoreError.tooLarge) { try scratch.store.save(from: scratch.file("big.svg", fits + Data([0x20]))) }
        #expect(scratch.stored.count == 1)
    }

    @Test func aRefusedFileStoresNothingNotEvenTheFolder() throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        #expect(throws: ProjectIconStoreError.unsupportedType) { try scratch.store.save(from: scratch.file("a.png", Data("nope".utf8))) }
        #expect(throws: ProjectIconStoreError.tooLarge) { try scratch.store.save(from: scratch.file("b.png", Data(count: 1_048_577))) }
        #expect(throws: ProjectIconStoreError.unreadableImage) { try scratch.store.save(from: scratch.root.appendingPathComponent("in/missing.png")) }
        #expect(throws: ProjectIconStoreError.unreadableImage) { try scratch.store.save(from: scratch.file("empty.png", Data())) }
        #expect(FileManager.default.fileExists(atPath: scratch.store.directory.path) == false)
    }

    @Test func theFolderIsTheTerminalIconsOneAndProjectIconsKeepTheirOwnRule() throws {
        let scratch = try Scratch()
        defer { scratch.end() }
        #expect(scratch.store.directory.path == CarrierPlaces(folder: scratch.root.path).terminalIcons)
        // a project icon store still takes any image ImageIO reads, at 256 px
        let projects = ProjectIconStore(folder: scratch.root.path)
        let name = try projects.save(from: scratch.file("big.gif", imageBytes(.gif, side: 600)))
        #expect(try size(of: #require(projects.existingURL(for: name))).width == 256)
    }
}

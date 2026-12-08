import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CarrierCore

private func temporaryFolder() throws -> URL {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory() + "carrier-picture-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
}

/// A solid gray PNG at `url`.
private func writeGray(_ gray: Double, to url: URL) throws {
    let context = try #require(CGContext(
        data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: gray, green: gray, blue: gray, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
    #expect(CGImageDestinationFinalize(destination))
}

@Suite(.serialized) struct BackgroundPictureTests {
    @Test func aStoredCopyIsDecodedAndMeasured() async throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(folder: carrier.path)
        try writeGray(1, to: sources.appendingPathComponent("white.png"))
        let name = try store.save(from: sources.appendingPathComponent("white.png"))

        let picture = try #require(await BackgroundPicture.load(named: name, in: store))
        #expect(picture.image.width == 64 && picture.image.height == 64)
        let measured = try #require(picture.legibility)
        #expect(measured.extremes.lightest > 240 && measured.hasFineDetail == false)
    }

    @Test func theLastPictureIsKeptSoTheSameFileIsNotDecodedAgain() async throws {
        let sources = try temporaryFolder(), carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: sources); try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(folder: carrier.path)
        try writeGray(0.5, to: sources.appendingPathComponent("gray.png"))
        let name = try store.save(from: sources.appendingPathComponent("gray.png"))

        let first = try #require(await BackgroundPicture.load(named: name, in: store))
        let second = try #require(await BackgroundPicture.load(named: name, in: store))
        #expect(first.image === second.image)
        // a copy that is gone is no picture, kept or not
        try FileManager.default.removeItem(at: try #require(store.fileURL(for: name)))
        #expect(await BackgroundPicture.load(named: name, in: store) == nil)
    }

    @Test func noNameAFileThatIsGoneOrANameThatIsNotACopyGivesNoPicture() async throws {
        let carrier = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: carrier) }
        let store = BackgroundImageStore(folder: carrier.path)
        #expect(await BackgroundPicture.load(named: nil, in: store) == nil)
        #expect(await BackgroundPicture.load(named: "\(UUID().uuidString.lowercased()).jpg", in: store) == nil)
        #expect(await BackgroundPicture.load(named: "../../etc/passwd", in: store) == nil)
    }
}

import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import CarrierCore

// What a person's picture becomes before it goes to the host: a PNG or JPEG of at most `ProjectIconImage.maxBytes`, scaled down, or a refusal that says it is too detailed.

/// A picture of `side` px that does not compress (every byte from a fixed generator), or a flat one.
private func picture(side: Int, noisy: Bool) throws -> CGImage {
    var bytes = [UInt8](repeating: 0xC8, count: side * side * 4)
    if noisy {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        for at in bytes.indices {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            bytes[at] = at % 4 == 3 ? 0xFF : UInt8(truncatingIfNeeded: state >> 33)
        }
    }
    let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
    let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    return try #require(CGImage(
        width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: space,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
}

private func side(of data: Data) throws -> Int {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let properties = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    return try #require(properties[kCGImagePropertyPixelWidth] as? Int)
}

private let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]

@Test func aPictureThatFitsStaysAPNGAtTheLargestSideAndNeverGrows() throws {
    let flat = try ProjectIconImage.fitting(picture(side: 600, noisy: false))
    #expect(flat.mime == .png && flat.data.starts(with: pngSignature) && flat.data.count <= ProjectIconImage.maxBytes)
    #expect(try side(of: flat.data) == 128)
    // a small picture is not scaled up
    #expect(try side(of: ProjectIconImage.fitting(picture(side: 40, noisy: false)).data) == 40)
}

@Test func aPictureThatDoesNotFitIsScaledDownUntilItDoesAndTheResultIsNeverOverTheHostsLimit() throws {
    let noisy = try ProjectIconImage.fitting(picture(side: 512, noisy: true))
    #expect(noisy.data.count <= ProjectIconImage.maxBytes && noisy.mime == .png)
    #expect(try side(of: noisy.data) < 128)
    #expect(ProjectIconImage.maxBytes == 32 * 1024)
}

@Test func whenNoPNGFitsAJPEGThatDoesIsKept() throws {
    let limit = 6_000
    let image = try ProjectIconImage.fitting(picture(side: 512, noisy: true), limit: limit)
    #expect(image.mime == .jpeg && image.data.starts(with: [0xFF, 0xD8, 0xFF]) && image.data.count <= limit)
}

@Test func aPictureNothingFitsIsRefusedAsTooDetailedAndTheWordsSayWhat() throws {
    #expect(throws: ProjectIconStoreError.tooDetailed) { try ProjectIconImage.fitting(picture(side: 512, noisy: true), limit: 64) }
    #expect(ProjectIconStoreError.tooDetailed.words(bundle: english.bundle, locale: english.locale) == Copy.projectsImageTooDetailed(bundle: english.bundle, locale: english.locale))
}

@Test func aFileIsReadAsImageIOReadsItAndAFileThatIsNotAnImageIsRefused() throws {
    let folder = NSTemporaryDirectory() + "carrier-icon-encoding-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }
    let url = URL(fileURLWithPath: folder + "/photo.png")
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, try picture(side: 1024, noisy: false), nil)
    #expect(CGImageDestinationFinalize(destination))
    let image = try ProjectIconImage.fitting(contentsOf: url)
    #expect(image.mime == .png && image.data.count <= ProjectIconImage.maxBytes)
    #expect(try side(of: image.data) == 128)

    let text = URL(fileURLWithPath: folder + "/notes.txt")
    try Data("not an image".utf8).write(to: text)
    #expect(throws: ProjectIconStoreError.unreadableImage) { try ProjectIconImage.fitting(contentsOf: text) }
}

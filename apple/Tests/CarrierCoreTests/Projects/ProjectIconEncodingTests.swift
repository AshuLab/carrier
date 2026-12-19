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

@Test func whenNoPNGFitsAJPEGThatDoesIsKept() throws {
    let limit = 6_000
    let image = try ProjectIconImage.fitting(picture(side: 512, noisy: true), limit: limit)
    #expect(image.mime == .jpeg && image.data.starts(with: [0xFF, 0xD8, 0xFF]) && image.data.count <= limit)
}

@Test func aPictureNothingFitsIsRefusedAsTooDetailedAndTheWordsSayWhat() throws {
    #expect(throws: ProjectIconStoreError.tooDetailed) { try ProjectIconImage.fitting(picture(side: 512, noisy: true), limit: 64) }
    #expect(ProjectIconStoreError.tooDetailed.words(bundle: english.bundle, locale: english.locale) == Copy.projectsImageTooDetailed(bundle: english.bundle, locale: english.locale))
}


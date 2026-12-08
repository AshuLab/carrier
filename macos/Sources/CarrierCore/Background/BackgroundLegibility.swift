import CoreGraphics
import Foundation

/// The darkest and the lightest part of an image, as gray from 0 to 255: the 5th and the 95th percentile of a 24 x 24 version of it, so a few
/// stray pixels do not decide.
public struct ImageExtremes: Equatable, Sendable {
    public var darkest: Double
    public var lightest: Double

    public init(darkest: Double, lightest: Double) {
        self.darkest = darkest
        self.lightest = lightest
    }
}

/// What the window needs to know about a background image so its text stays readable over it.
public struct BackgroundLegibility: Equatable, Sendable {
    public var extremes: ImageExtremes
    /// Much detail at the scale of a pixel (a texture, foliage, text): it fights the text even where the average is fine, so it asks for some blur.
    public var hasFineDetail: Bool

    /// Reads `image` the way the prototype did: gray of 24 x 24 for the extremes, and the mean difference between horizontal neighbours of 96 x 96 for the detail.
    /// nil when the machine cannot make the small bitmaps (logged).
    public init?(measuring image: CGImage) {
        guard let coarse = Self.pixels(of: image, side: 24), let fine = Self.pixels(of: image, side: 96) else {
            NSLog("Carrier: the background image could not be measured")
            return nil
        }
        let gray = coarse.map { Self.gray($0.red, $0.green, $0.blue) }.sorted()
        extremes = ImageExtremes(darkest: gray[gray.count * 5 / 100], lightest: gray[gray.count * 95 / 100])
        var difference = 0.0, pairs = 0.0
        for row in 0..<96 {
            for column in 0..<95 {
                let left = fine[row * 96 + column], right = fine[row * 96 + column + 1]
                difference += abs(left.red - right.red) + abs(left.green - right.green) + abs(left.blue - right.blue)
                pairs += 3
            }
        }
        hasFineDetail = difference / pairs > 14
    }

    public init(extremes: ImageExtremes, hasFineDetail: Bool) {
        self.extremes = extremes
        self.hasFineDetail = hasFineDetail
    }

    /// The least blur, in points, that an image with fine detail gets.
    public var minimumBlur: Double { hasFineDetail ? 10 : 0 }

    /// The smallest veil, from 0 to 1 in steps of 0.01 and at most 0.9, that keeps `text` at 4.5 to 1 (WCAG AA) over the window color veiled
    /// over the worst part of the image: the lightest for the dark scheme, the darkest for the light one. A veil of `v` is `v` of the window
    /// color and the rest the image.
    public func veilFloor(scheme: ThemeScheme, window: RGBA, text: RGBA) -> Double {
        let adverse = (scheme == .dark ? extremes.lightest : extremes.darkest) / 255
        let image = RGBA(red: adverse, green: adverse, blue: adverse)
        for step in 0...90 {
            let veiled = image.blended(toward: window, fraction: Double(step) / 100)
            if text.contrastRatio(with: veiled) >= 4.5 { return Double(step) / 100 }
        }
        return 0.9
    }

    private static func gray(_ red: Double, _ green: Double, _ blue: Double) -> Double { 0.299 * red + 0.587 * green + 0.114 * blue }

    /// `image` drawn into `side` x `side` pixels, row by row, each channel from 0 to 255.
    private static func pixels(of image: CGImage, side: Int) -> [(red: Double, green: Double, blue: Double)]? {
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        return (0..<side * side).map { (Double(bytes[$0 * 4]), Double(bytes[$0 * 4 + 1]), Double(bytes[$0 * 4 + 2])) }
    }
}

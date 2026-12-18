#if os(iOS)
import UIKit

extension ProviderMark {
    /// The icon in the file at `url` as a template, nil when it cannot be read.
    static func templateImage(at url: URL) -> UIImage? {
        guard let svg = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return SVGImage.image(svg)?.withRenderingMode(.alwaysTemplate)
    }

    /// Where the middle of `image`'s drawing is, as a fraction of its box from the top left; nil when nothing is drawn, or it is drawn all over the box.
    static func inkCenter(of image: UIImage) -> CGPoint? {
        let side = 96
        // our own alpha-only bitmap: the system's renderer picks its pixel format (16 bits in the simulator), and this one is read at one byte a pixel whatever the device
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue),
            let data = context.data
        else { return nil }
        // UIKit draws with the origin at the top left, which a bitmap context has at the bottom
        context.translateBy(x: 0, y: CGFloat(side))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        UIGraphicsPopContext()
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var low = (x: side, y: side), high = (x: -1, y: -1)
        for y in 0..<side {
            for x in 0..<side {
                let alpha = bytes[y * side + x]
                if alpha > 26 {
                    low = (min(low.x, x), min(low.y, y))
                    high = (max(high.x, x), max(high.y, y))
                }
            }
        }
        return high.x >= low.x ? CGPoint(x: Double(low.x + high.x + 1) / 2 / Double(side), y: Double(low.y + high.y + 1) / 2 / Double(side)) : nil
    }
}
#endif

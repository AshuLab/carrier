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
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: side, height: side)
        guard let picture = UIGraphicsImageRenderer(size: size, format: format).image(actions: { _ in image.draw(in: CGRect(origin: .zero, size: size)) }).cgImage,
              let data = picture.dataProvider?.data, let bytes = CFDataGetBytePtr(data), picture.bitsPerPixel == 32
        else { return nil }
        let alphaFirst = picture.alphaInfo == .premultipliedFirst || picture.alphaInfo == .first || picture.alphaInfo == .noneSkipFirst
        var low = (x: side, y: side), high = (x: -1, y: -1)
        for y in 0..<side {
            for x in 0..<side {
                let alpha = bytes[y * picture.bytesPerRow + x * 4 + (alphaFirst ? 0 : 3)]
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

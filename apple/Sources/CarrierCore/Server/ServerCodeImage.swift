import CoreGraphics
import CoreImage

/// The QR of a server code's link as an image: black modules on white with the quiet zone a scanner needs, each module a whole number of pixels so the edges stay sharp at any size the view draws it.
/// The same on the Mac (Settings › Server) and on the iPhone. `side` is the size to reach or pass, in pixels; nil when the text cannot be encoded.
public func serverCodeImage(_ text: String, side: Int = 480) -> CGImage? {
    guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
    filter.setValue(Data(text.utf8), forKey: "inputMessage")
    filter.setValue("M", forKey: "inputCorrectionLevel")
    guard let code = filter.outputImage else { return nil }
    let quiet = 4.0
    let padded = code.composited(over: CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -quiet, dy: -quiet)))
    let scale = max(1, (Double(side) / padded.extent.width).rounded(.up))
    // nearest-neighbour: the generator's one pixel per module is enlarged without blurring
    let grown = padded.samplingNearest().transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    return CIContext().createCGImage(grown, from: grown.extent)
}

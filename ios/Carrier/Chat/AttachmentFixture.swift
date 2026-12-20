import CarrierCore
import UIKit

/// Fixture mode's `--fixture-attach`: pictures drawn here and written to a folder of their own, as attached files in each state of an upload (up, going, and with `failed` one that failed), so the box can be seen with no picker and no host.
/// Nothing is sent: the chip that goes never ends, and a retry of the failed one goes to the fixture host like any other file.
@MainActor func fixtureAttachments(failed: Bool) -> [AttachedFile] {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fixture-attach-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    func picture(_ name: String, _ colors: [UIColor]) -> AttachedFile {
        let size = CGSize(width: 240, height: 320)
        let data = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
            let gradient = CGGradient(colorsSpace: nil, colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
        }
        let url = folder.appendingPathComponent(name)
        try? data.write(to: url)
        var file = AttachedFile(path: url.path, kind: .image, size: Int64(data.count))
        file.source = url.path
        return file
    }
    var done = picture("Screenshot.jpg", [.systemIndigo, .systemTeal])
    done.copy = HostCopy(id: UUID().uuidString.lowercased(), at: Date())
    var going = picture("Photo.jpg", [.systemOrange, .systemPink])
    going.uploading = going.size.map { $0 / 3 }
    var files = [done, going]
    if failed {
        var bad = picture("Photo 2.jpg", [.systemGreen, .systemYellow])
        bad.problem = .notUploaded
        files.append(bad)
    }
    return files
}

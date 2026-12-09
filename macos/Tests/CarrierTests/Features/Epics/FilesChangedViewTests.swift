import AppKit
@testable import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

private let longDirectory = "packages/some-very-long-package-name/src/deeply/nested/directory/with/many/levels/and/even/more/"

/// The height of the row drawn at `width`.
@MainActor private func rowHeight(_ directory: String, _ name: String, alsoIn: [String] = [], width: CGFloat) throws -> Int {
    let row = FileRow(
        path: directory + name, directory: directory, name: name, category: .code,
        added: 120, removed: 14, alsoIn: alsoIn
    )
    let renderer = ImageRenderer(content: FileRowView(row: row).frame(width: width).environment(\.colorScheme, .dark))
    renderer.scale = 1
    return try #require(renderer.cgImage).height
}

// A row is the name over one line of directory however long the path is: the directory gives way, cut in the middle.
@MainActor @Test func aVeryLongPathKeepsTheRowTheSameHeight() throws {
    let short = try rowHeight("src/", "a.ts", width: 360)
    #expect(try rowHeight(longDirectory, "TokenRefreshScheduler.ts", width: 360) == short)
    #expect(try rowHeight(longDirectory, "TokenRefreshScheduler.ts", alsoIn: ["Slice #642"], width: 360) == short)
}

// The bundled SVG is really drawn (the system decodes it), and the fallback symbol is too.
@MainActor @Test func theFileIconDrawsTheBundledSVGAndTheFallbackSymbol() throws {
    for path in ["src/app.ts", "archive.xyz"] {
        let renderer = ImageRenderer(content: FileIconView(path: path).frame(width: 20, height: 20))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var ink = false
        for x in 0..<bitmap.pixelsWide { for y in 0..<bitmap.pixelsHigh where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.05 { ink = true } }
        #expect(ink, "\(path)")
    }
}

@MainActor @Test(arguments: FileIconSet.allCases) func everyBundledFileIconIsOneTheSystemCanRead(set: FileIconSet) throws {
    let licence = try #require(set.licenceURL)
    let files = try FileManager.default.contentsOfDirectory(at: licence.deletingLastPathComponent(), includingPropertiesForKeys: nil)
    let icons = files.filter { $0.pathExtension == "svg" }
    #expect(icons.count > 250)
    for url in icons { #expect((FileIconImages.image(url)?.size.width ?? 0) > 0, "\(url.lastPathComponent)") }
}

// pnpm has a light twin: the same image draws differently in each appearance.
@MainActor @Test func aFileIconWithALightTwinFollowsTheAppearance() throws {
    guard case .bundled(_, let url) = fileIcon("pnpm-lock.yaml") else {
        Issue.record("no icon")
        return
    }
    let image = try #require(FileIconImages.image(url))
    func drawn(_ name: NSAppearance.Name) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        try #require(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            image.draw(in: NSRect(x: 0, y: 0, width: 32, height: 32))
            NSGraphicsContext.restoreGraphicsState()
        }
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }
    #expect(try drawn(.aqua) != drawn(.darkAqua))
}

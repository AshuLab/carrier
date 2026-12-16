import AppKit
import CarrierCore
import CoreGraphics
import Foundation
import Testing
@testable import Carrier

private func makeCGImage(width: Int = 64, height: Int = 64) throws -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.setFillColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try #require(context.makeImage())
}

@MainActor @Test func iconImageCacheLoadsValidPNGAndReturnsNilWhenMissingOrCorrupt() throws {
    let folder = NSTemporaryDirectory() + "carrier-icon-cache-\(UUID().uuidString)"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: folder) }

    let store = ProjectIconStore.terminalIcons(folder: folder)
    let saved = try store.save(cgImage: try makeCGImage())

    let loaded = try #require(ProjectIconImageCache.image(named: saved, in: store))
    #expect(loaded.size.width > 0 && loaded.size.height > 0)

    // deleting the copy immediately makes it nil so the tile falls back to color and mark
    store.delete(saved)
    #expect(ProjectIconImageCache.image(named: saved, in: store) == nil)
    #expect(ProjectIconImageCache.image(named: "missing.png", in: store) == nil)

    // a corrupt file in terminal-icons does not fail and returns nil
    try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
    let corruptURL = try #require(store.fileURL(for: "broken.png"))
    try Data("not a png".utf8).write(to: corruptURL)
    #expect(ProjectIconImageCache.image(named: "broken.png", in: store) == nil)
}

/// Waits for the picture `images` is asked for, which comes with the host's answer.
@MainActor private func picture(_ ref: ProjectIconImageRef, in images: ProjectIconImages, tries: Int = 1200) async -> Data? {
    for _ in 0..<tries {
        if let data = images.data(for: ref) { return data }
        try? await Task.sleep(for: .milliseconds(25))
    }
    return nil
}

@MainActor @Test func aProjectsPictureIsDrawnFromTheBytesItsHostGaveAndNilBeforeThemOrWhenThereIsNone() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    let rows = projectRows(try await host.listProjects())
    let studio = rows[4]
    let ref = ProjectIconImageRef(path: studio.path, name: try #require(studio.iconImage))
    let images = ProjectIconImages(host: host)
    // the first read starts the ask and draws nothing yet
    #expect(ProjectIconImageCache.image(for: ref, in: images) == nil)
    #expect(await picture(ref, in: images) != nil)
    let drawn = try #require(ProjectIconImageCache.image(for: ref, in: images))
    #expect(drawn.size.width > 0)
    // a project whose entry names no picture the host has is never drawn, and the host is not trusted to name another one's
    let none = ProjectIconImageRef(path: rows[3].path, name: "missing.png")
    #expect(await picture(none, in: images, tries: 40) == nil, "nothing arrives for a project with no picture")
    #expect(ProjectIconImageCache.image(for: none, in: images) == nil)
}

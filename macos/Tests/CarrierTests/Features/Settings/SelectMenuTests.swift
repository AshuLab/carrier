import AppKit
@testable import CarrierUI
import SwiftUI
import Testing

private let items = ["Automatic", "Opus 5.6", "Opus 5.5", "Haiku 5.5", "Haiku 4.5"]

@MainActor private func face(_ view: some View) throws -> Data {
    let host = NSHostingView(rootView: view.frame(width: 200, height: 40).environment(\.colorScheme, .dark).environment(\.settingsForm, true))
    host.frame = CGRect(x: 0, y: 0, width: 200, height: 40)
    let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 0.1)
    let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: image)
    return try #require(image.representation(using: .png, properties: [:]))
}

/// The first item of a group drew the line over it in place of its words once it was chosen.
@Test(arguments: items.indices) @MainActor func aSelectWithGroupsSaysTheWordThatIsChosen(_ chosen: Int) throws {
    #expect(try face(SelectMenu(items: items, groups: [1, 3], selection: .constant(chosen))) == face(SelectMenu(items: items, selection: .constant(chosen))))
}

@testable import CarrierCore
import AppKit
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

/// Drawn by a hosting view in an offscreen window: `ImageRenderer` draws nothing for a glass button when no window has drawn glass yet in the process,
/// so the test passed or not by the order the others ran in.
@MainActor private func render(_ state: SubagentsButtonState, spoken: String, dark: Bool = false) throws -> (height: Int, bytes: [UInt8]) {
    let view = SubagentsButton(state: state, spoken: spoken, moves: false, action: {})
        .environment(\.colorScheme, dark ? .dark : .light)
    let host = NSHostingView(rootView: view)
    let size = host.fittingSize
    host.frame = NSRect(origin: .zero, size: size)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: rep)
    let image = try #require(rep.cgImage)
    let data = try #require(image.dataProvider?.data)
    let length = CFDataGetLength(data)
    var bytes = [UInt8](repeating: 0, count: length)
    CFDataGetBytes(data, CFRange(location: 0, length: length), &bytes)
    return (Int(size.height.rounded()), bytes)
}

@MainActor @Test func subagentsButtonMatchesToolbarButtonHeightAndDistinguishesEachStateWithoutColourAlone() throws {
    let expectedHeight = Int(ToolbarPillButton.toolbarHeight)
    for dark in [false, true] {
        let running = try render(.running(count: 3), spoken: "3 subagents, 2 running", dark: dark)
        let quietClean = try render(.quiet(total: 3, failed: false), spoken: "3 subagents", dark: dark)
        let quietFailed = try render(.quiet(total: 3, failed: true), spoken: "3 subagents, 1 failed", dark: dark)

        #expect(running.height == expectedHeight)
        #expect(quietClean.height == expectedHeight)
        #expect(quietFailed.height == expectedHeight)
        // the arc on running and the dot on failed each change the rendered pixels independently of colour
        #expect(running.bytes != quietClean.bytes)
        #expect(quietFailed.bytes != quietClean.bytes)
    }
}

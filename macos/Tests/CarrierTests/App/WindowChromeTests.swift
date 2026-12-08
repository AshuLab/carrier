import AppKit
import CarrierCore
import Testing
@testable import Carrier

@MainActor private func chromeWindow() -> (NSWindow, WindowChrome) {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    let chrome = WindowChrome()
    chrome.attach(to: window)
    return (window, chrome)
}

// The header is ours: the title bar is transparent and says nothing, and the window has no toolbar of its own.
@MainActor @Test func theWindowKeepsATransparentTitleBarWithNoTitleAndNoToolbar() {
    let (window, _) = chromeWindow()
    #expect(window.titlebarAppearsTransparent)
    #expect(window.titleVisibility == .hidden)
    #expect(window.toolbar == nil)
}

// The three buttons are in the middle of the header row, the first in line with the header's first item, one pitch apart.
@MainActor @Test func theWindowsButtonsSitWhereTheHeaderWantsThem() throws {
    let (window, _) = chromeWindow()
    let frameView = try #require(window.contentView?.superview)
    let place = HeaderMetrics.trafficLights
    var lefts: [CGFloat] = []
    for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
        let frame = try #require(window.standardWindowButton(kind)).convert(try #require(window.standardWindowButton(kind)).bounds, to: nil)
        lefts.append(frame.minX)
        #expect(abs((frameView.bounds.height - frame.midY) - place.centerY) < 0.5)
    }
    #expect(lefts[0] == place.left)
    #expect(lefts[1] - lefts[0] == lefts[2] - lefts[1])
}

// The desktop can only show through a window that is not opaque and has no color; solid windows get the system's opaque one back.
@MainActor @Test func theWindowIsClearOnlyWhileTheDesktopShowsThrough() {
    let (window, chrome) = chromeWindow()
    #expect(window.isOpaque)
    chrome.showDesktop(true)
    #expect(window.isOpaque == false && window.backgroundColor == .clear)
    chrome.showDesktop(false)
    #expect(window.isOpaque && window.backgroundColor == .windowBackgroundColor)
}

// Asked before the window is there (the first frame of the view is), it is done once the window is attached.
@MainActor @Test func aWishForTheDesktopBeforeTheWindowIsAttachedIsKept() {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
    let chrome = WindowChrome()
    chrome.showDesktop(true)
    #expect(window.isOpaque)
    chrome.attach(to: window)
    #expect(window.isOpaque == false)
}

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

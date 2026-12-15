@testable import CarrierCore
@testable import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

// The Line numbers setting decides whether a block of code is numbered, whatever its length.
// Drawn in a window, not by ImageRenderer: a block that does not wrap scrolls sideways, and ImageRenderer leaves what a scroll holds undrawn.
@MainActor private func picture(_ code: String, lineNumbers: Bool) throws -> Data {
    UserDefaults.standard.set(lineNumbers, forKey: Preference.appearanceMonoLineNumbers.name)
    defer { UserDefaults.standard.removeObject(forKey: Preference.appearanceMonoLineNumbers.name) }
    let host = NSHostingView(rootView: CodeBlockView(language: "swift", code: code).frame(width: 400))
    host.frame = NSRect(origin: .zero, size: host.fittingSize)
    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: rep)
    return try #require(rep.tiffRepresentation)
}

// A block of two lines shows its numbers when the setting is on.
@MainActor @Test func aShortBlockIsNumberedWhenTheSettingIsOn() throws {
    let code = "let a = 1\nlet b = 2"
    #expect(try picture(code, lineNumbers: true) != picture(code, lineNumbers: false))
}

// A block of eight lines shows no numbers when the setting is off.
@MainActor @Test func aLongBlockIsNotNumberedWhenTheSettingIsOff() throws {
    let code = (1...8).map { "let a\($0) = \($0)" }.joined(separator: "\n")
    #expect(try picture(code, lineNumbers: true) != picture(code, lineNumbers: false))
}

// With Wrap long lines off the numbers are a column beside the code, drawn by other code than the wrapped rows.
@MainActor @Test func aBlockThatDoesNotWrapFollowsTheSetting() throws {
    UserDefaults.standard.set(false, forKey: Preference.appearanceMonoWrap.name)
    defer { UserDefaults.standard.removeObject(forKey: Preference.appearanceMonoWrap.name) }
    let code = "let a = 1\nlet b = 2"
    #expect(try picture(code, lineNumbers: true) != picture(code, lineNumbers: false))
}

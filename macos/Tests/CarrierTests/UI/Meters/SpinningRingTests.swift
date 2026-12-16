import AppKit
@testable import CarrierUI
import SwiftUI
import Testing
@testable import Carrier
import CarrierCore

@MainActor @Test func animatingTwiceKeepsTheSameAnimationAndStoppingRemovesIt() throws {
    let ring = RingLayer.make(diameter: 16, lineWidth: 2.5, color: NSColor.systemGreen.cgColor, animate: true)
    let first = try #require(ring.arc.animation(forKey: RingLayer.spinKey))
    ring.setAnimating(true)
    #expect(ring.arc.animation(forKey: RingLayer.spinKey) === first)
    ring.setAnimating(false)
    #expect(ring.arc.animationKeys() == nil)
}

@MainActor @Test func theGlyphHostFollowsTheSameGating() {
    let host = RingHostView(symbol: .refresh, diameter: 10)
    #expect(host.layer?.sublayers?.first?.contents != nil)
    #expect(host.animating == false)
    host.windowVisible = true
    #expect(host.animating)
    host.reduceMotion = true
    #expect(host.animating == false)
    host.reduceMotion = false
    host.windowVisible = false
    #expect(host.animating == false)
}

@MainActor @Test(arguments: [EpicMenuState.needsYou, .running, .waiting, .ready])
func everyStateDrawsAGlyph(state: EpicMenuState) throws {
    let renderer = ImageRenderer(content: StateGlyph(state: state))
    renderer.scale = 2
    let image = try #require(renderer.cgImage)
    #expect(image.width == 40 && image.height == 40)
}

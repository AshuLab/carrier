import AppKit
import CarrierCore
@testable import CarrierUI
import Testing

/// A looping motion runs by the rule of the rings (a window that can be seen, Reduce Motion off) and, unlike them, also needs `Viewing` to say someone looks.
@MainActor @Test func glowEdgeTurnsOnlyWhileItMayMove() {
    let view = GlowEdgeView()
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 60)
    view.layout()
    #expect(view.turning == false)
    view.windowVisible = true
    #expect(view.turning && view.breathing == false)
    view.reduceMotion = true
    #expect(view.turning == false)
    view.reduceMotion = false
    view.looking = false
    #expect(view.turning == false)
    view.looking = true
    #expect(view.turning)
}

@MainActor @Test func aWaitingEdgeBreathesInsteadOfTurning() {
    let view = GlowEdgeView()
    view.windowVisible = true
    view.waiting = true
    #expect(view.breathing && view.turning == false)
    view.waiting = false
    #expect(view.turning && view.breathing == false)
}

@MainActor @Test func aLoopTakesNoClicks() {
    let view = GlowEdgeView()
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 40)
    #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil)
}

@MainActor @Test func theSweepStartsAgainWhenTheWidthChangesAndRestsOutsideWhileStill() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = NSRect(x: 0, y: 0, width: 100, height: 10)
    view.layout()
    #expect(view.light.position.x == -30 && view.animating == false)
    view.windowVisible = true
    let first = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(first.toValue as? CGFloat == 130)
    view.frame = NSRect(x: 0, y: 0, width: 200, height: 10)
    view.layout()
    let second = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(second.toValue as? CGFloat == 260)
    view.windowVisible = false
    #expect(view.animating == false)
}

@MainActor @Test func theSparkFollowsTheSameGating() {
    let view = SparkView(size: 11)
    #expect(view.animating == false)
    view.windowVisible = true
    #expect(view.animating)
    view.reduceMotion = true
    #expect(view.animating == false)
}

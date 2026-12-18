#if os(iOS)
@testable import CarrierUI
import SwiftUI
import Testing
import UIKit

/// The loops run on the iPhone by the same rule as on the Mac (a window that can be seen, Reduce Motion off, someone looks) and stop when the view leaves the window or the window hides.
@MainActor private func onScreen(_ view: UIView, width: CGFloat = 200, height: CGFloat = 60) -> UIWindow {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
    window.isHidden = false
    view.frame = window.bounds
    window.addSubview(view)
    view.layoutIfNeeded()
    return window
}

@MainActor @Test func theGlowTurnsOnlyWhileItsViewIsInAVisibleWindow() {
    let view = GlowEdgeView()
    #expect(view.turning == false)
    let window = onScreen(view)
    #expect(view.turning && view.breathing == false)
    view.reduceMotion = true
    #expect(view.turning == false)
    view.reduceMotion = false
    view.looking = false
    #expect(view.turning == false)
    view.looking = true
    #expect(view.turning)
    window.isHidden = true
    #expect(view.turning == false)
    window.isHidden = false
    #expect(view.turning)
    view.removeFromSuperview()
    #expect(view.turning == false)
}

@MainActor @Test func aWaitingGlowBreathesInsteadOfTurning() {
    let view = GlowEdgeView()
    view.waiting = true
    _ = onScreen(view)
    #expect(view.breathing && view.turning == false)
}

@MainActor @Test func aLoopTakesNoTouches() {
    let view = GlowEdgeView()
    _ = onScreen(view)
    #expect(view.hitTest(CGPoint(x: 10, y: 10), with: nil) == nil)
}

@MainActor @Test func theSweepRunsInAWindowAndRestsOutsideWhileStill() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = CGRect(x: 0, y: 0, width: 100, height: 10)
    view.layoutIfNeeded()
    #expect(view.light.position.x == -30 && view.animating == false)
    let window = onScreen(view, width: 100, height: 10)
    let first = try #require(view.light.animation(forKey: "sweep") as? CABasicAnimation)
    #expect(first.toValue as? CGFloat == 130)
    view.removeFromSuperview()
    #expect(view.animating == false)
    _ = window
}

@MainActor @Test func theSparkRunsInAWindowAndStopsWhenItLeaves() {
    let view = SparkView(size: 11)
    #expect(view.animating == false)
    _ = onScreen(view, width: 11, height: 11)
    #expect(view.animating)
    view.removeFromSuperview()
    #expect(view.animating == false)
}

@MainActor @Test func aRingTurnsOnlyInAVisibleWindowWithoutReduceMotion() {
    let view = RingHostView(diameter: 16, lineWidth: 2.5, color: .systemGreen)
    #expect(view.animating == false)
    let window = onScreen(view, width: 16, height: 16)
    #expect(view.animating)
    view.reduceMotion = true
    #expect(view.animating == false)
    view.reduceMotion = false
    window.isHidden = true
    #expect(view.animating == false)
    window.isHidden = false
    view.removeFromSuperview()
    #expect(view.animating == false)
}

@MainActor @Test func theWorkingRingTurnsInAVisibleWindowAndStopsWhenItLeaves() {
    func turning(_ layer: CALayer) -> Bool {
        layer.animation(forKey: "turn") != nil || (layer.sublayers ?? []).contains(where: turning)
    }
    let view = WorkingRingHostView(size: 32, radius: 8)
    #expect(turning(view.layer) == false)
    _ = onScreen(view, width: 32, height: 32)
    #expect(turning(view.layer))
    view.reduceMotion = true
    #expect(turning(view.layer) == false)
    view.reduceMotion = false
    #expect(turning(view.layer))
    view.removeFromSuperview()
    #expect(turning(view.layer) == false)
}

/// The scene's state is followed from its notifications: while `willEnterForeground` is delivered `activationState` still says `.background`, so reading it there froze every loop for good.
@MainActor @Test func theSceneNotificationsMoveTheBackgroundFlag() {
    #expect(SceneVisibility.inBackground(after: UIScene.didEnterBackgroundNotification, was: false))
    #expect(SceneVisibility.inBackground(after: UIScene.willEnterForegroundNotification, was: true) == false)
    #expect(SceneVisibility.inBackground(after: UIScene.didActivateNotification, was: true) == false)
    #expect(SceneVisibility.inBackground(after: UIWindow.didBecomeHiddenNotification, was: true))
    #expect(SceneVisibility.inBackground(after: UIWindow.didBecomeVisibleNotification, was: false) == false)
}

/// The test host has no scene for a bare window, so the scene's notifications are posted with no object (the watch listens to any scene then); with a real scene it is that scene.
@MainActor @Test func aLoopStopsInTheBackgroundAndRunsAgainWhenTheSceneComesBack() throws {
    let view = SweepView(tint: .white, period: 2, span: 0.5, from: -0.3, to: 1.3)
    view.frame = CGRect(x: 0, y: 0, width: 100, height: 10)
    let window = onScreen(view, width: 100, height: 10)
    let scene = window.windowScene
    let center = NotificationCenter.default
    func post(_ name: Notification.Name) { center.post(name: name, object: scene) }
    #expect(view.animating)
    post(UIScene.didEnterBackgroundNotification)
    #expect(view.animating == false)
    #expect(view.light.animation(forKey: "sweep") == nil)
    post(UIScene.willEnterForegroundNotification)
    #expect(view.animating)
    #expect(view.light.animation(forKey: "sweep") != nil)
    post(UIScene.didEnterBackgroundNotification)
    post(UIScene.didActivateNotification)
    #expect(view.animating)
    // a hidden window stays hidden when its scene wakes
    window.isHidden = true
    post(UIScene.willEnterForegroundNotification)
    #expect(view.animating == false)
    _ = window
}

/// The SwiftUI call, not only the view: a skeleton row, a shimmer and the rings in a hosted window each get a looping layer that runs, and it stops when the window goes.
@MainActor @Test func theSwiftUIPiecesHostALoopThatRunsInTheWindow() async throws {
    func loops(in view: UIView) -> [UIView] {
        (view is LoopHostView || view is RingHostView || view is WorkingRingHostView ? [view] : []) + view.subviews.flatMap(loops)
    }
    let content = VStack {
        SkeletonRow()
        Text("Working").modifier(Shimmer(active: true))
        SpinningRing()
        WorkingRing()
        Twinkle()
        GlowEdge(color: .purple, waiting: false, moves: true).frame(width: 80, height: 40)
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
    let host = UIHostingController(rootView: content)
    window.rootViewController = host
    window.isHidden = false
    host.view.layoutIfNeeded()
    try await Task.sleep(for: .milliseconds(200))
    let found = loops(in: host.view)
    // the skeleton's tile and three lines, the shimmer, the spark, the glow, a ring and a working ring
    #expect(found.count == 9)
    let hosts = found.compactMap { $0 as? LoopHostView }
    #expect(hosts.count == 7)
    // the spark's glyph is drawn from the icons
    let spark = try #require(hosts.compactMap { $0 as? SparkView }.first)
    #expect(spark.layer.sublayers?.first?.contents != nil)
    #expect(hosts.allSatisfy { $0.running })
    window.isHidden = true
    #expect(hosts.allSatisfy { $0.running == false })
}
#endif

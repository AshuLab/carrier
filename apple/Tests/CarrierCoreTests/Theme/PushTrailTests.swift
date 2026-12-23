import CarrierCore
import Testing

private enum Screen: Int, PushScreen {
    case root = 0, child = 1, grandchild = 2
    var depth: Int { rawValue }
}

private func drawn(_ trail: PushTrail<Screen>) -> [String] {
    trail.layers.map { "\($0.screen)\($0.leaving ? " leaving" : "")\($0.direction.map { " \($0)" } ?? "")" }
}

@Test func aPushTrailGoesForwardToADeeperScreenAndBackToOneAbove() {
    #expect(PushDirection(from: 0, to: 1) == .forward && PushDirection(from: 2, to: 1) == .back && PushDirection(from: 1, to: 1) == .forward)
    var trail = PushTrail(Screen.root)
    #expect(trail.current == .root && drawn(trail) == ["root"])
    trail.go(to: .root)
    #expect(drawn(trail) == ["root"])
    trail.go(to: .child)
    #expect(trail.current == .child && drawn(trail) == ["root leaving forward", "child forward"])
    trail.settle()
    #expect(drawn(trail) == ["child forward"])
    trail.go(to: .root)
    #expect(drawn(trail) == ["child leaving back", "root back"])
}

@Test func aPushTrailTakesBackAScreenThatIsStillGoingOutAndLeavesTheOthersOnTheirWay() {
    var trail = PushTrail(Screen.root)
    trail.go(to: .child)
    trail.go(to: .root)
    #expect(trail.current == .root && drawn(trail) == ["root back", "child leaving back"])
    trail.go(to: .child)
    trail.go(to: .grandchild)
    #expect(drawn(trail) == ["root leaving forward", "child leaving forward", "grandchild forward"])
    trail.go(to: .root)
    #expect(drawn(trail) == ["root back", "child leaving forward", "grandchild leaving back"])
    trail.settle()
    #expect(drawn(trail) == ["root back"])
}

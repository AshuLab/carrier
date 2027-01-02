#if os(macOS) // macOS only: the Fleet activity belongs to the Mac app (docs/specs/fleet-live-activity.md)
import ActivityKit

/// The Fleet activity as macOS carries it from the app, which starts and updates it, to the extension (`macos/Sources/FleetActivity`), which draws it.
@available(macOS 27.3, *)
public struct FleetActivityAttributes: ActivityAttributes {
    public typealias ContentState = FleetActivityContent

    public init() {}
}
#endif

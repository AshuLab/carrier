import CarrierCore
import SwiftUI
import WidgetKit

/// The widget extension inside Carrier.app (`Contents/PlugIns/FleetActivity.appex`, put together by `build-app.sh`): macOS runs it to draw the Fleet activity.
@main
struct FleetActivityExtension: WidgetBundle {
    var body: some Widget {
        if #available(macOS 27.3, *) { FleetActivityWidget() }
    }
}

@available(macOS 27.3, *)
struct FleetActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FleetActivityAttributes.self) { context in
            Text(context.state.step)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { Text(context.state.step) }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                Text(context.state.step)
            } minimal: {
                Text(context.state.step)
            }
        }
    }
}

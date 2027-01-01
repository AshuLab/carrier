import CarrierCore
import CarrierUI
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
            let epic = context.state.lead
            VStack(spacing: Tokens.Space.s8) {
                HStack {
                    FleetActivityPlace(epic)
                    Spacer()
                    FleetActivityStep(epic, stale: context.isStale)
                }
                .padding(.horizontal, Tokens.Space.s20).padding(.top, Tokens.Space.s14)
                FleetActivityWords(epic, stale: context.isStale)
            }
            .activityBackgroundTint(.black).widgetURL(context.state.ownAddress)
        } dynamicIsland: { context in
            let epic = context.state.lead
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FleetActivityPlace(epic).padding(.leading, Tokens.Space.s20).padding(.top, Tokens.Space.s3)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    FleetActivityStep(epic, stale: context.isStale).padding(.trailing, Tokens.Space.s20).padding(.top, Tokens.Space.s3)
                }
                DynamicIslandExpandedRegion(.bottom) { FleetActivityWords(epic, stale: context.isStale) }
            } compactLeading: {
                FleetActivityMark()
            } compactTrailing: {
                FleetActivityStep(epic, stale: context.isStale)
            } minimal: {
                FleetActivityNarrow(epic, stale: context.isStale)
            }
            .widgetURL(context.state.ownAddress)
        }
    }
}

extension FleetActivityContent {
    /// What a click outside the button opens, in the scheme of the app this extension is inside of.
    fileprivate var ownAddress: URL? { address.url(scheme: FleetAddress.scheme(ofBundle: Bundle.main.bundleIdentifier)) }
}

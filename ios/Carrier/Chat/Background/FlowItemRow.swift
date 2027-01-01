import CarrierCore
import CarrierUI
import SwiftUI

/// One entry of what an agent did, where nothing can be asked of it: a subagent's view and a session of Fleet.
struct FlowItemRow: View {
    let item: FlowItem
    /// Tells the entries of one view from another's.
    let key: String
    @Binding var flipped: Set<String>
    /// Opens the subagent of a slice; nil where there is nowhere to go, and then a slice is not drawn.
    var openSlice: ((LaneSection) -> Void)?

    var body: some View {
        switch item {
        case .message(let id, let text):
            PhoneMarkdownView(text: text, key: "\(key)-\(id)")
        case .note(_, let text):
            Text(text).scaledFont(13).foregroundStyle(.secondary)
        case .error(_, let text):
            Text(text).scaledFont(14).foregroundStyle(.red)
        case .tools(let id, let group, let live):
            ChatToolGroupView(id: "\(key)-\(id)", group: group, live: live, flipped: $flipped).environment(\.feedRowId, "\(key)-\(id)")
        case .skill(_, let call):
            Text("\(Text(Copy.chatSkill()).fontWeight(.semibold)) \(call.arg)").scaledFont(13).foregroundStyle(.secondary)
        case .slice(let lane):
            if let openSlice { SliceCardRowView(row: sliceCard(lane: lane), prURL: nil) { openSlice(lane) } }
        }
    }
}

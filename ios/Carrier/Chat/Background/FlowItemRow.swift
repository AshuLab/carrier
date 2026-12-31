import CarrierCore
import CarrierUI
import SwiftUI

/// One entry of what an agent did, where nothing can be asked of it: a subagent's view and a session of Fleet.
struct FlowItemRow: View {
    let item: FlowItem
    /// Tells the entries of one view from another's.
    let key: String
    @Binding var flipped: Set<String>
    /// Opens the subagent of a slice.
    var openSlice: (LaneSection) -> Void = { _ in }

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
            SliceCardRowView(row: sliceCard(lane: lane), prURL: nil) { openSlice(lane) }
        }
    }
}

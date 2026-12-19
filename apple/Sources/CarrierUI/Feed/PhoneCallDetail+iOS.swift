#if os(iOS) // iOS only: the phone opens a step in place with its first lines; the Mac's `CallDetailView` folds where the Output length setting says
import CarrierCore
import SwiftUI

/// What a step opens to in the phone's feed, from the top: how it ended when it did not end well (in red), the command whole with its Copy when the row cut it, and the first lines of the output or of the diff,
/// numbered, with a button under them that opens the whole text in a view of its own ("See all", with how many more lines there are). The rest of the output is not drawn here (it is a text the length of the session's work, in a cell that measures itself):
/// only its first lines are made into the block's text, and Copy takes all of it when the person taps.
struct PhoneCallDetail: View {
    let call: ToolCall
    /// How many lines of an output or a diff show.
    static let preview = 6
    @Environment(\.feedActions) private var actions
    @Environment(\.feedRowId) private var rowId

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            if let ending { Text(ending).foldFont(12.5, weight: .semibold).foregroundStyle(.red) }
            if call.diff.isEmpty == false {
                block(language: "diff", file: call.arg.isEmpty ? nil : call.arg, lines: call.output)
            } else {
                // the row cuts a long command, and a short one is not the whole of what the person may want to copy: the phone always shows it
                if call.kind == .shell, call.arg.isEmpty == false { CodeBlockView(language: "bash", code: call.arg) }
                if case .mcp = call.kind, call.session == nil, call.arg.isEmpty == false {
                    CodeBlockView(language: resolvedCodeLanguage(nil, code: call.arg) ?? Copy.chatCodeArguments(), code: call.arg, preview: Self.preview)
                }
                if let text = call.session != nil ? call.wholeText?.components(separatedBy: "\n") : (call.output.isEmpty ? nil : call.output) {
                    block(language: Copy.chatCodeOutput(), file: nil, lines: text)
                } else {
                    Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).foldFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
                }
            }
        }
    }

    /// The first lines of `lines` as a block, and the way to all of them.
    private func block(language: String, file: String?, lines: [String]) -> some View {
        let call = call, actions = actions, rowId = rowId
        return CodeBlockView(
            language: language, file: file, code: lines.prefix(Self.preview).joined(separator: "\n"), preview: Self.preview, more: max(0, lines.count - Self.preview),
            copyAll: { lines.joined(separator: "\n") }, seeAll: rowId.map { id in { actions.seesAll(id, call) } })
    }

    /// How the step ended, when it did not end well.
    private var ending: String? {
        switch call.status {
        case .failed: Copy.chatFailed()
        case .stopped: Copy.phoneStepStopped()
        case .running, .ok: nil
        }
    }
}
#endif

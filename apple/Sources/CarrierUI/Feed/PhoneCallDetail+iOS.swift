#if os(iOS) // iOS only: the phone opens a step in place with its first lines; the Mac's `CallDetailView` folds where the Output length setting says
import CarrierCore
import SwiftUI

/// What a step opens to in the phone's feed, from the top: how it ended when it did not end well (in red), the command whole with its Copy when the row cut it, and the first lines of the output or of the diff,
/// numbered, with how many more there are. The rest of the output is not drawn here (it is a text the length of the session's work, in a cell that measures itself): its place is the quiet note under the lines, and Copy takes all of it.
struct PhoneCallDetail: View {
    let call: ToolCall
    /// How many lines of an output or a diff show.
    static let preview = 6

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            if let ending { Text(ending).foldFont(12.5, weight: .semibold).foregroundStyle(.red) }
            if call.diff.isEmpty == false {
                CodeBlockView(language: "diff", file: call.arg.isEmpty ? nil : call.arg, code: call.output.joined(separator: "\n"), preview: Self.preview)
            } else {
                // the row cuts a long command, and a short one is not the whole of what the person may want to copy: the phone always shows it
                if call.kind == .shell, call.arg.isEmpty == false { CodeBlockView(language: "bash", code: call.arg) }
                if case .mcp = call.kind, call.session == nil, call.arg.isEmpty == false {
                    CodeBlockView(language: resolvedCodeLanguage(nil, code: call.arg) ?? Copy.chatCodeArguments(), code: call.arg, preview: Self.preview)
                }
                if let text = shown {
                    CodeBlockView(language: Copy.chatCodeOutput(), code: text, preview: Self.preview)
                } else {
                    Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).foldFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
                }
            }
        }
    }

    /// How the step ended, when it did not end well.
    private var ending: String? {
        switch call.status {
        case .failed: Copy.chatFailed()
        case .stopped: Copy.phoneStepStopped()
        case .running, .ok: nil
        }
    }

    /// What the call brought, as one text: a call on a session says it in words (what was read, the message, the sessions), any other is the provider's own output.
    private var shown: String? {
        if call.session != nil { return call.sessionDetail }
        return call.output.isEmpty ? nil : call.output.joined(separator: "\n")
    }
}
#endif

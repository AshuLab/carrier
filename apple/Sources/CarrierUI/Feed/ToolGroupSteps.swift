import CarrierCore
import SwiftUI

extension Color {
    /// The colour of a step's icon: enough to be told apart on the card's glass, in both schemes.
    static let stepNodeInk = Color.primary.opacity(0.85)
}

/// One thought: two lines of it, and the whole of it when the person taps.
struct ThoughtRowView: View {
    let key: String
    let thought: Thought
    @Binding var flipped: Set<String>

    var body: some View {
        FoldCardRow(.thought(thought.text), node: .thought, spoken: Copy.chatThoughtSpoken(text: thought.text), open: flipped.contains(key), toggle: { flip(key, in: $flipped) }) { EmptyView() }
    }
}

/// One call: what, on what and a short result; a failed call is red. It opens to the diff of a change or the provider's output.
/// A call on another session (a read, a message, a stop, a list) is the same row: the verb, the session's current title as a link that opens it
/// (a list names none) and how many messages or sessions it brought.
struct CallRowView: View {
    let key: String
    let call: ToolCall
    @Binding var flipped: Set<String>
    @Environment(\.workingHost) private var host
    @Environment(\.feedActions) private var actions
    @AppStorage(Preference.chatToolOutput) private var mode
    @AppStorage(Preference.chatOpensFailedCalls) private var opensFailed

    private var sessionId: String? { call.session?.id }

    /// The session's title as the window knows it now.
    private var sessionTitle: String? { sessionId.map { ReferenceCatalog.of(host).title(of: $0) ?? Copy.chatReachGone() } }

    var body: some View {
        let open = call.opensByDefault(mode, opensFailed: opensFailed) != flipped.contains(key)
        let title = sessionTitle
        let subject = title ?? call.subject
        let result = call.result()
        var row = FoldCardRow(
            .call(label: call.label, subject: subject),
            node: call.status == .running ? .running : .icon(call.stepKind.icon),
            result: call.status == .running || result.isEmpty ? nil : result,
            failed: call.status == .failed,
            spoken: spoken(subject: subject, result: result), open: open, toggle: { flip(key, in: $flipped) }
        ) { CallDetailView(call: call) }
        if let title, let id = sessionId {
            row = row.foldRowAction(Copy.chatReferenceOpen()) { actions.open(id) }.foldRowSubject {
                Button { actions.open(id) } label: { Text(title).fontWeight(.semibold).lineLimit(1).truncationMode(.tail) }
                    .buttonStyle(.carrier(.link)).help(Copy.chatReferenceOpen())
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // the link inside the row is not an element of its own: opening the session is a named action of the row
        return row
    }

    /// The row as it is spoken: a call with no subject (a list of sessions) does not leave a gap before the comma.
    private func spoken(subject: String, result: String) -> String {
        let said = result.isEmpty ? Copy.chatCallRunning() : result
        return subject.isEmpty ? Copy.chatCallSpokenNoSubject(label: call.label, result: said) : Copy.chatCallSpoken(label: call.label, subject: subject, result: said)
    }
}

/// What a call opens to: a change as its diff, anything else as the command (when it does not fit the row) and the output, each in the
/// code block of the messages, folded where the Output length setting says.
struct CallDetailView: View {
    let call: ToolCall
    @State private var showAll = false
    @AppStorage(Preference.chatOutputLength) private var lines
    @AppStorage(Preference.chatDiffStyle) private var diffStyle

    var body: some View {
        #if os(iOS)
        PhoneCallDetail(call: call)
        #else
        macDetail
        #endif
    }

    #if os(macOS)
    @ViewBuilder private var macDetail: some View {
        if call.diff.isEmpty == false {
            DiffView(rows: call.diff, showAll: $showAll, style: diffStyle).clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.control))
        } else {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                // the row cuts a long or multi-line command in the middle: opened, the call shows all of it
                if call.kind == .shell, call.arg.contains("\n") || call.arg.count > 80 { CodeBlockView(language: "bash", code: call.arg) }
                if case .mcp = call.kind, call.session == nil, call.arg.isEmpty == false {
                    CodeBlockView(language: resolvedCodeLanguage(nil, code: call.arg) ?? Copy.chatCodeArguments(), code: call.arg)
                }
                if let text = shown {
                    CodeBlockView(language: Copy.chatCodeOutput(), code: text, foldAfter: OutputLength(rawValue: lines)?.rawValue ?? AppPreferences.defaultOutputLength.rawValue, spare: 0)
                } else {
                    Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).foldFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
                }
            }
        }
    }
    #endif

    /// What the call brought, as one text: a call on a session says it in words (what was read, the message, the sessions), any other is the provider's own output.
    private var shown: String? {
        if call.session != nil { return call.sessionDetail }
        return call.output.isEmpty ? nil : call.output.joined(separator: "\n")
    }
}

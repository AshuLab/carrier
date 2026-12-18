import CarrierCore
import CarrierUI
import SwiftUI

extension Color {
    /// The fill of a step's node and the colour of its icon: enough to be told apart on the card's glass, in both schemes.
    static let stepNodeFill = Color.primary.opacity(0.14)
    static let stepNodeInk = Color.primary.opacity(0.85)
}

/// One thought: two lines of it, and the whole of it when the person taps.
struct ThoughtRowView: View {
    let key: String
    let thought: Thought
    @Binding var flipped: Set<String>

    var body: some View {
        let whole = flipped.contains(key)
        HStack(alignment: .top, spacing: Tokens.Space.s10) {
            Glyph(.sparkles, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(Color.thought)
                .frame(width: LogMetrics.node, height: LogMetrics.node).background(Circle().fill(Color.thought.opacity(0.24)))
            // as tall as the icon at least, so the first line is level with it
            Text(thought.text).scaledFont(12.5).lineSpacing(2).foregroundStyle(.secondary).lineLimit(whole ? nil : 2).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: LogMetrics.node, alignment: .topLeading).textSelection(.enabled)
        }
        .padding(.vertical, Tokens.Space.s6)
        .contentShape(Rectangle())
        .onTapGesture { flip(key, in: $flipped) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Copy.chatThoughtSpoken(text: thought.text))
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
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button {
                flip(key, in: $flipped)
            } label: {
                HStack(spacing: Tokens.Space.s10) {
                    node
                    Text(call.label).fontWeight(.medium)
                    if let title, let id = sessionId {
                        Button { actions.open(id) } label: { Text(title).fontWeight(.semibold).lineLimit(1).truncationMode(.tail) }
                            .buttonStyle(.carrier(.link)).help(Copy.chatReferenceOpen())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Text(subject).codeFont(12).lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if call.status != .running {
                        StateMark(shape: call.status.shape, size: 11, weight: .semibold).foregroundStyle(.red)
                        Text(result).foregroundStyle(call.status == .failed ? .red : .secondary)
                    }
                    LogChevron(open: open)
                }
                .scaledFont(12)
                .foregroundStyle(call.status == .failed ? .red : .primary)
                .padding(.trailing, Tokens.Space.s6).frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken(subject: subject, result: result))
            .accessibilityHint(open ? Copy.chatCallHintHide() : Copy.chatCallHintShow())
            // the link inside the row is not an element of its own: opening the session is a named action of the row
            .accessibilityActions { if let id = sessionId { Button(Copy.chatReferenceOpen()) { actions.open(id) } } }
            if open { CallDetailView(call: call).padding(.leading, Tokens.Space.s24).padding(.top, Tokens.Space.s6).padding(.bottom, Tokens.Space.s6) }
        }
    }

    /// The row as it is spoken: a call with no subject (a list of sessions) does not leave a gap before the comma.
    private func spoken(subject: String, result: String) -> String {
        let said = result.isEmpty ? Copy.chatCallRunning() : result
        return subject.isEmpty ? Copy.chatCallSpokenNoSubject(label: call.label, result: said) : Copy.chatCallSpoken(label: call.label, subject: subject, result: said)
    }

    /// The call's node on the rail: its kind, a ring while it goes, red when it failed.
    @ViewBuilder private var node: some View {
        ZStack {
            Circle().fill(call.status == .failed ? Color.red.opacity(0.18) : .stepNodeFill)
            if call.status == .running {
                SpinningRing(diameter: 9, lineWidth: 1.3, color: .secondaryLabelColor)
            } else {
                Glyph(call.stepKind.icon, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(call.status == .failed ? Color.red : .stepNodeInk)
            }
        }
        .frame(width: LogMetrics.node, height: LogMetrics.node)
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
                    Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).scaledFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
                }
            }
        }
    }

    /// What the call brought, as one text: a call on a session says it in words (what was read, the message, the sessions), any other is the provider's own output.
    private var shown: String? {
        if call.session != nil { return call.sessionDetail }
        return call.output.isEmpty ? nil : call.output.joined(separator: "\n")
    }
}

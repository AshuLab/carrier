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
struct CallRowView: View {
    let key: String
    let call: ToolCall
    @Binding var flipped: Set<String>
    @AppStorage(Preference.chatToolOutput) private var mode
    @AppStorage(Preference.chatOpensFailedCalls) private var opensFailed

    var body: some View {
        let open = call.opensByDefault(mode, opensFailed: opensFailed) != flipped.contains(key)
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button {
                flip(key, in: $flipped)
            } label: {
                HStack(spacing: Tokens.Space.s10) {
                    node
                    Text(call.label).fontWeight(.medium)
                    Text(call.subject).codeFont(12).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if call.status != .running {
                        StateMark(shape: call.status.shape, size: 11, weight: .semibold).foregroundStyle(.red)
                        Text(call.result()).foregroundStyle(call.status == .failed ? .red : .secondary)
                    }
                    LogChevron(open: open)
                }
                .scaledFont(12)
                .foregroundStyle(call.status == .failed ? .red : .primary)
                .padding(.trailing, Tokens.Space.s6).frame(height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Copy.chatCallSpoken(label: call.label, subject: call.subject, result: call.result().isEmpty ? Copy.chatCallRunning() : call.result()))
            .accessibilityHint(open ? Copy.chatCallHintHide() : Copy.chatCallHintShow())
            if open { CallDetailView(call: call).padding(.leading, Tokens.Space.s24).padding(.top, Tokens.Space.s6).padding(.bottom, Tokens.Space.s6) }
        }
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

/// One read of a session, a step of the run like any call: what it did, the session's title as a link that opens it, how many messages it brought
/// (or why it failed), and the chevron that opens what was read. Opened by default as the Tool output setting says, as a call is.
struct SessionReadRowView: View {
    let key: String
    let call: ToolCall
    @Binding var flipped: Set<String>
    @Environment(\.workingHost) private var host
    @Environment(\.feedActions) private var actions
    @AppStorage(Preference.chatToolOutput) private var mode
    @AppStorage(Preference.chatOpensFailedCalls) private var opensFailed

    private var title: String { call.sessionRead.flatMap { ReferenceCatalog.of(host).title(of: $0) } ?? Copy.chatReachGone() }

    private func openSession() { if let id = call.sessionRead { actions.open(id) } }

    /// What the line says of the result: how many messages it brought, or that it failed or was stopped; nothing while it runs or when the answer did not say.
    private func result(_ messages: Int?) -> String {
        switch call.status {
        case .ok: messages.map { Copy.chatReachMessages(count: $0) } ?? ""
        case .running: ""
        case .failed, .stopped: call.result()
        }
    }

    var body: some View {
        let open = call.opensByDefault(mode, opensFailed: opensFailed) != flipped.contains(key)
        let messages = call.sessionReadMessages
        let result = result(messages)
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s10) {
                node
                Text(Copy.chatReachRead()).fontWeight(.medium)
                Button(action: openSession) { Text(title).fontWeight(.semibold).lineLimit(1).truncationMode(.tail) }
                    .buttonStyle(.carrier(.link)).help(Copy.chatReferenceOpen())
                Spacer(minLength: Tokens.Space.s8)
                if call.status == .failed || call.status == .stopped { StateMark(shape: call.status.shape, size: 11, weight: .semibold).foregroundStyle(.red) }
                Text(result).foregroundStyle(call.status == .failed ? .red : .secondary).lineLimit(1)
                LogChevron(open: open)
            }
            .scaledFont(12)
            .foregroundStyle(call.status == .failed ? .red : .primary)
            .padding(.trailing, Tokens.Space.s6).frame(height: 26)
            .contentShape(Rectangle())
            .onTapGesture { flip(key, in: $flipped) }
            // one element like a call's row: it unfolds, and opening the session is its own named action
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(Copy.chatCallSpoken(label: Copy.chatReachRead(), subject: title, result: spoken(result)))
            .accessibilityHint(open ? Copy.chatCallHintHide() : Copy.chatCallHintShow())
            .accessibilityAction { flip(key, in: $flipped) }
            .accessibilityAction(named: Text(Copy.chatReferenceOpen()), openSession)
            if open { detail.padding(.leading, Tokens.Space.s24).padding(.top, Tokens.Space.s6).padding(.bottom, Tokens.Space.s6) }
        }
    }

    /// The result as it is spoken: never empty, so the label does not end in a comma.
    private func spoken(_ result: String) -> String {
        if result.isEmpty == false { return result }
        return call.status == .running ? Copy.chatCallRunning() : Copy.chatResultDone()
    }

    @ViewBuilder private var detail: some View {
        if let text = call.sessionReadDetail {
            Text(text).scaledFont(12).foregroundStyle(call.status == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).scaledFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
        }
    }

    /// The node on the rail: the session mark, a ring while it goes, red when it failed.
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
                if case .mcp = call.kind, call.arg.isEmpty == false {
                    CodeBlockView(language: resolvedCodeLanguage(nil, code: call.arg) ?? Copy.chatCodeArguments(), code: call.arg)
                }
                if call.output.isEmpty {
                    Text(call.status == .running ? Copy.chatCallRunningDots() : Copy.chatCallNoOutput()).scaledFont(11.5).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s6)
                } else {
                    CodeBlockView(language: Copy.chatCodeOutput(), code: call.output.joined(separator: "\n"), foldAfter: OutputLength(rawValue: lines)?.rawValue ?? AppPreferences.defaultOutputLength.rawValue, spare: 0)
                }
            }
        }
    }
}

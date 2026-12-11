import CarrierCore
import CarrierUI
import SwiftUI

/// What the agent did with another session or agent, as one line that names it: a click on the name opens the session, and the line opens
/// to show the task or the message. A list of sessions is a card of those that are working now.
struct SessionReachRow: View {
    let reach: SessionReach
    @Environment(\.feedActions) private var actions
    @State private var open = false
    private var catalog: ReferenceCatalog { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
            line
            if reach.action == .listed, reach.status == .ok { working }
            if open, let detail = reach.detail {
                Text(detail).scaledFont(12).foregroundStyle(.secondary).textSelection(.enabled)
                    .padding(.leading, Tokens.Space.s20).fixedSize(horizontal: false, vertical: true)
            }
        }
        // the titles and states are the host's now, read once when the line first shows something it does not know
        .task(id: reach.sessionId ?? reach.childId) {
            if reach.action == .listed || reach.childId != nil || reach.sessionId.map({ catalog.title(of: $0) == nil }) == true { await catalog.load() }
        }
    }

    private var line: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(reach.status == .failed ? .warning : .message, size: 12).foregroundStyle(reach.status == .failed ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            Text(words).scaledFont(12).foregroundStyle(.secondary)
            if reach.action == .delegated, let agent = reach.agent {
                AccountMark(account: agent, size: 13)
                Text(agent).scaledFont(12, weight: .semibold)
                let chosen = [reach.model, reach.effort].compactMap { $0 }.joined(separator: " · ")
                if chosen.isEmpty == false { Text(chosen).scaledFont(12).foregroundStyle(.secondary) }
                if let state = childState { Text(state).scaledFont(12).foregroundStyle(.secondary) }
            } else if let id = reach.sessionId {
                Button { actions.open(id) } label: { Text(catalog.title(of: id) ?? Copy.chatReachGone()).scaledFont(12, weight: .semibold).lineLimit(1) }
                    .buttonStyle(.plain).foregroundStyle(.tint).help(Copy.chatReferenceOpen())
            }
            if let messages = reach.messages { Text(Copy.chatReachMessages(count: messages)).scaledFont(12).foregroundStyle(.secondary) }
            if reach.status == .running { ProgressView().controlSize(.mini) }
            if reach.status == .failed { Text(Copy.chatResultFailed()).scaledFont(12).foregroundStyle(.orange) }
            if reach.status == .stopped { Text(Copy.chatResultStopped()).scaledFont(12).foregroundStyle(.secondary) }
            if reach.detail != nil {
                Button { open.toggle() } label: { Glyph(open ? .chevronDown : .chevronRight, size: 9).foregroundStyle(.secondary).frame(width: 16, height: 16).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityLabel(words).accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
            }
        }
    }

    private var words: String {
        switch reach.action {
        case .read: Copy.chatReachRead()
        case .created: Copy.chatReachCreated()
        case .sent: Copy.chatReachSent()
        case .stopped: Copy.chatReachStopped()
        case .listed: Copy.chatReachListed()
        case .delegated: Copy.chatReachDelegated()
        }
    }

    /// Whether the child a delegation started still works: its parent's summary says.
    private var childState: String? {
        reach.childId.flatMap { id in catalog.sessions.flatMap(\.children).first { $0.id == id } }.flatMap { stateWords($0.state) }
    }

    private func stateWords(_ state: ChatSession.State) -> String? {
        switch state {
        case .working: Copy.chatReachWorking()
        case .waitingApproval: Copy.chatReachWaiting()
        case .preparing: Copy.chatReachPreparing()
        case .idle: nil
        }
    }

    @ViewBuilder private var working: some View {
        let busy = catalog.sessions.filter { $0.state != .idle && $0.id != actions.sessionId }
        if busy.isEmpty {
            Text(Copy.chatReachNoneWorking()).scaledFont(12).foregroundStyle(.secondary).padding(.leading, Tokens.Space.s20)
        } else {
            VStack(spacing: Tokens.Space.none) {
                ForEach(busy, id: \.id) { session in
                    HoverRow(action: { actions.open(session.id) }) { _ in
                        HStack(spacing: Tokens.Space.s8) {
                            Circle().fill(session.state == .waitingApproval ? Color.orange : Color.green).frame(width: 8, height: 8)
                            Text(session.title ?? Copy.chatReferenceUntitled()).scaledFont(13, weight: .medium).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(stateWords(session.state) ?? "").scaledFont(12).foregroundStyle(session.state == .waitingApproval ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                        }
                        .padding(.horizontal, Tokens.Space.s10).frame(height: 30)
                    }
                }
            }
            .padding(Tokens.Space.s5)
            .frame(maxWidth: 440)
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(Color.secondary.opacity(0.25)))
        }
    }
}

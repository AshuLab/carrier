import CarrierCore
import CarrierUI
import SwiftUI

/// What came back from a session this chat created or a provider run it started, as another row of the card's own pieces (`DelegationCard`): `.workCard()` and its 30 pt line, with the state's mark (`LeadView`), what happened
/// ("Answered", "Failed" or "Needs you"), the title of the session, the link and the chevron. Opened, which it is until the person folds it, it shows the answer, the failure in red or what the session asks for, and a Secondary button that
/// says where it goes: "Open session" opens the created session as any conversation, "View run" opens the provider run read-only. It stands where the event falls, and VoiceOver announces it when it arrives.
struct HandBackRow: View {
    let back: HandBack
    let rowId: String
    /// Whether the event is of this moment: the history, and a row scrolled back to, is simply there.
    let arrives: Bool
    @Environment(\.feedActions) private var actions
    @State private var local = FeedRowState()

    private var open: Bool { actions.model?.state(ofRow: rowId).choice ?? local.choice ?? true }

    private var lead: ChatToolGroupView.Lead {
        switch back.outcome {
        case .answered: .done
        case .failed: .failed
        case .needsYou: .waiting
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            line
            if open { detail }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .workCard()
        .onAppear { if arrives { AccessibilityNotification.Announcement(back.spoken()).post() } }
    }

    private func toggle() { flipCard { (actions.model?.state(ofRow: rowId) ?? local).choice = !open } }

    private var line: some View {
        HStack(spacing: Tokens.Space.s10) {
            Button(action: toggle) {
                HStack(spacing: Tokens.Space.s10) {
                    LeadView(lead: lead)
                    Text(back.words()).scaledFont(12.5, weight: .semibold).fixedSize()
                    Text(back.title.isEmpty ? Copy.chatReferenceUntitled() : back.title).scaledFont(12.5).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: Tokens.Space.s8)
                    CardChevron(open: open, width: 16)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(back.spoken())
            .accessibilityValue(open ? Copy.chatReachOpened() : Copy.chatReachFolded())
            .accessibilityHint(open ? Copy.chatToolHintHide() : Copy.chatToolHintShow())
            IconButton(icon: .arrowUpRight, name: back.openWords(), size: .mini) { actions.open(back.session) }
        }
        .scaledFont(12, weight: .medium)
        .frame(height: 30)
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if back.answer.isEmpty == false {
                switch back.outcome {
                case .answered: MarkdownView(text: back.answer, ended: true)
                case .failed: Text(back.answer).scaledFont(12).foregroundStyle(.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                case .needsYou:
                    VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                        Text(Copy.chatDelegationAsks()).sectionLabel()
                        Text(back.answer).codeFont(11.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Button { actions.open(back.session) } label: { Label(back.openWords(), icon: .arrowUpRight) }
                .buttonStyle(.carrier(.secondary, size: .small))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s10)
    }
}

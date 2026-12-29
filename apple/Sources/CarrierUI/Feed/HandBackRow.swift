import CarrierCore
import SwiftUI

/// What came back from a session this chat created or a provider run it started, as another row of the card's own pieces (`DelegationCard`): `.workCard()` and its 30 pt line, with the state's mark (`FoldStatusMark`), what happened
/// ("Answered", "Failed" or "Needs you"), the title of the session, the link and the chevron. Opened, which it is until the person folds it, it shows the answer, the failure in red or what the session asks for, and a Secondary button that
/// says where it goes: "Open session" opens the created session as any conversation, "View run" opens the provider run read-only. It stands where the event falls, and VoiceOver announces it when it arrives.
public struct HandBackRow: View {
    let back: HandBack
    let rowId: String
    /// The host of the chat the row is in.
    let host: String
    /// Whether the event is of this moment: the history, and a row scrolled back to, is simply there.
    let arrives: Bool
    /// The answer as the area draws its markdown (the Mac with AppKit, the iPhone with UIKit): given the text, which is ended.
    let markdown: (String) -> AnyView
    @Environment(\.feedActions) private var actions
    @State private var local = FeedRowState()
    @Environment(\.pieceTheme) private var theme

    public init(back: HandBack, host: String, rowId: String, arrives: Bool, markdown: @escaping (String) -> AnyView) {
        self.host = host
        self.back = back
        self.rowId = rowId
        self.arrives = arrives
        self.markdown = markdown
    }

    private var open: Bool { actions.model?.state(ofRow: rowId).choice ?? local.choice ?? true }

    private var status: FoldStatus {
        switch back.outcome {
        case .answered: .done
        case .failed: .failed
        case .needsYou: .waiting
        }
    }

    private var title: String { back.title.isEmpty ? Copy.chatReferenceUntitled() : back.title }

    /// The other host the session is on, when it is.
    private var place: HostPlace? { ReferenceCatalog.of(host).place(serverId: back.serverId, name: back.hostName) }

    public var body: some View {
        let place = place
        var card = FoldCard(label: back.spoken(on: place), open: open, toggle: toggle, status: status, summary: title, title: back.words()) { detail }
        if let place { card = card.foldAccessory { HostTag(place).fixedSize() } }
        if HostPlace.opens(place) {
            card = card.foldAction { IconButton(icon: .arrowUpRight, name: "\(back.openWords()), \(title)", size: .mini) { actions.open(back.session, on: place?.id) } }
        }
        return card.onAppear { if arrives { AccessibilityNotification.Announcement(back.spoken(on: place)).post() } }
    }

    private func toggle() { flipCard { (actions.model?.state(ofRow: rowId) ?? local).choice = !open } }

    private var detail: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if back.answer.isEmpty == false {
                switch back.outcome {
                case .answered: markdown(back.answer)
                case .failed: markdown(back.answer).foregroundStyle(.red)
                case .needsYou:
                    VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                        Text(Copy.chatDelegationAsks()).sectionLabel()
                        Text(back.answer).foldCode(11.5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            // side by side, or one under the other when the window or the text size leave no room for both
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Space.s8) {
                    openButton
                    Spacer(minLength: Tokens.Space.s8)
                    reading
                }
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    openButton
                    reading
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, Tokens.Space.s28)
    }

    @ViewBuilder private var openButton: some View {
        let place = place
        if HostPlace.opens(place) {
            Button { actions.open(back.session, on: place?.id) } label: { Label(back.openWords(), icon: .arrowUpRight) }
                .buttonStyle(.carrier(.secondary, size: .small)).fingerTall()
        }
    }

    /// Whether this chat has the answer: words, or the button when nobody told the agent and the chat can take a message.
    @ViewBuilder private var reading: some View {
        if actions.model?.answersAsked.contains(back.session) == true, back.reading == .unread {
            note(Copy.chatHandBackSent(), icon: .check, color: .secondary)
        } else if back.reading == .unread {
            if actions.model?.takesMessages == true, actions.model?.archived != true {
                Button(action: read) { Text(back.readWords()) }
                    .buttonStyle(.carrier(.secondary, size: .small)).fingerTall()
                    .disabled(actions.model?.busy == true)
                    .tooltip(actions.model?.busy == true ? Copy.chatHandBackReadItBusy() : "")
                    .accessibilityLabel("\(back.readWords()), \(title)")
                    .accessibilityHint(actions.model?.busy == true ? Copy.chatHandBackReadItBusy() : "")
            }
        } else if let words = back.readingWords() {
            note(words, icon: back.reading == .waiting ? nil : .check, color: back.reading == .waiting ? theme.accent : .secondary)
        }
    }

    private func note(_ words: String, icon: AppIcon?, color: Color) -> some View {
        HStack(spacing: Tokens.Space.s4) {
            if let icon { Glyph(icon, size: 11, bold: true) }
            Text(words).foldFont(11.5)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    private func read() {
        guard let model = actions.model else { return }
        Task { await model.readAnswer(back) }
    }
}

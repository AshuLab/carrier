import CarrierCore
import CarrierUI
import SwiftUI

/// What a row asks of the conversation: the way out a cut offers.
struct FeedRowActions {
    let retry: () -> Void
    let continueTurn: () -> Void
    let retryPreparation: () -> Void
    let cancelPreparation: () -> Void
    /// What the host says of the preparation it is on, for its card.
    let preparationFailed: (PreparationGroup) -> Bool
    let preparationRefusal: () -> String?
}

/// A row of the feed as its cell draws it. The kind is picked inside it, so a cell is one view whatever it holds; the message being written is its own view (`StreamingAnswer`), which reads the text itself, so an update of it evaluates
/// that view and no other.
struct FeedItemView: View {
    let item: FeedItem
    let model: ConversationModel
    let host: String
    let actions: FeedRowActions

    var body: some View {
        content.padding(.horizontal, Tokens.Space.s16)
    }

    @ViewBuilder private var content: some View {
        switch item.content {
        case .preparation(let group):
            PreparationGroupView(
                group: group, failed: actions.preparationFailed(group), refusal: group.live ? actions.preparationRefusal() : nil, retry: actions.retryPreparation, cancel: actions.cancelPreparation)
        case .working:
            HStack(spacing: Tokens.Space.s8) {
                SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabel)
                Text(Copy.phoneChatWorking()).scaledFont(15).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        case .row(let row):
            self.row(row)
        }
    }

    @ViewBuilder private func row(_ row: FeedRow) -> some View {
        switch row {
        case .user(let id, let text):
            UserMessage(id: id, text: text, time: item.time)
        case .agent(_, _, true):
            StreamingAnswer(streamed: model.streamed)
        case .agent(let id, let text, false):
            AgentMessage(id: id, text: text, time: item.time, summary: item.summary, who: ProviderIdentityStore.shared.shortName(of: item.agent, host: host))
        case .turnEnd(_, let summary):
            Text(summary.text()).scaledFont(13).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        case .tools(let id, let group):
            RunRow(id: id, group: group, work: item.work, model: model)
        case .handedOver(let id, let reach):
            DelegationCard(reach: reach, host: host, rowId: id)
        case .handedBack(let id, let back):
            HandBackRow(back: back, rowId: id, arrives: item.time.map { (0..<3).contains(Date().timeIntervalSince(Date(ms: $0))) } ?? false) { AnyView(PhoneMarkdownView(text: $0, key: "\(id)/answer")) }
        case .approval:
            EmptyView() // over the message box, never in the feed
        case .decided(_, let text, let allow):
            ApprovalDecidedView(text: text, allow: allow).frame(maxWidth: .infinity, alignment: .leading)
        case .line(_, let text):
            Text(text).codeFont(12).foregroundStyle(.secondary).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        case .forked(_, let from, let turn, let filesRewound):
            ContextCutDivider(glyph: .gitBranch, title: Copy.chatForkedTitle(), notes: [from, Copy.chatForkedTurn(turn: turn)], detail: filesRewound ? nil : Copy.chatForkedWithoutFiles(), tint: filesRewound ? nil : .orange)
        case .notice(_, .conversationLost, let text):
            ContextCutDivider(glyph: .warning, title: SessionNotice.conversationLost.title(), detail: text, tint: .orange)
        case .notice(_, let notice, let text):
            AlertView(.warning, title: notice.title(), line: text)
        case .switched(_, let switched), .switching(_, let switched):
            AgentSwitchDivider(switched: switched, host: host, working: { if case .switching = row { true } else { false } }())
        case .cleared(_, let freed):
            ContextCutDivider(glyph: .brush, title: Copy.chatClearedTitle(), notes: [clearedFreedText(freed)].compactMap { $0 })
        case .compacted(_, let cut):
            ContextCutDivider(
                glyph: cut.error == nil ? .arrowsMinimize : .warning, title: cut.title(), notes: [cut.saved].compactMap { $0 },
                // the phone says the sizes under the capsule; the paragraph only when the compaction failed, since it holds why
                detail: cut.error == nil ? cut.sizes(auto: false) : cut.detail(agent: ProviderIdentityStore.shared.shortName(of: item.agent, host: host)), tint: cut.error == nil ? nil : .red)
        case .error(let id, let text):
            ContextCutDivider(
                glyph: .warning, title: failedTurnBanner(agent: ProviderIdentityStore.shared.shortName(of: item.agent, host: host), error: text).title, tint: .red,
                action: item.offersWayOut ? CutAction(glyph: .refresh, title: Copy.pieceTryAgain(), run: actions.retry) : nil, error: text,
                errorBlock: { AnyView(CodeBlockView(language: Copy.chatCodeOutput(), code: $0)) }, rowState: model.state(ofRow: id))
        case .stopped:
            ContextCutDivider(glyph: .stopFilled, title: Copy.chatStoppedTurn(), tint: .orange, action: item.offersWayOut ? CutAction(glyph: .playFilled, title: Copy.chatContinue(), run: actions.continueTurn) : nil)
        }
    }
}

/// What the person wrote: a bubble on the right with the quote it replies to, the names of what was attached, its texts and its code in the order they were written. A long press offers Copy.
struct UserMessage: View {
    let id: String
    let text: String
    let time: Int?
    @Environment(\.pieceTheme) private var theme
    @AppStorage(Preference.chatLineSpacing) private var spacing

    var body: some View {
        // the files that came with it are chips over the bubble, and the bubble is what the person wrote
        let split = splitQuote(text)
        let attached = splitAttachments(split.rest)
        let parts = messageParts(attached.text)
        // the quote is inside the first bubble of words; a message that starts with a pasted text or a block of code has it as a bubble of its own
        let quoteInBubble = parts.first.map { if case .typed = $0 { true } else { false } } ?? false
        VStack(alignment: .trailing, spacing: Tokens.Space.s8) {
            if let quote = split.quote, quoteInBubble == false { QuoteInset(text: quote).padding(Tokens.Space.s12).background(bubble) }
            if attached.paths.isEmpty == false { AttachedNames(paths: attached.paths) }
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                partView(part, index: index, quote: split.quote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, Tokens.Space.s40)
        .contentShape(.contextMenuPreview, Rectangle())
        .contextMenu {
            Button { UIPasteboard.general.string = text } label: { Label(Copy.chatCopyMessage(), systemImage: "doc.on.doc") }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Copy.phoneChatYou())
        .accessibilityValue(text)
        .accessibilityAction(named: Copy.chatCopyMessage()) { UIPasteboard.general.string = text }
    }

    @ViewBuilder private func partView(_ part: MessagePart, index: Int, quote: String?) -> some View {
        switch part {
        case .typed(let words):
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                if index == 0, let quote { QuoteInset(text: quote) }
                Text(words).scaledFont(16).lineSpacing(spacing.extraOverNormal(forSize: 16))
            }
            .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s10).background(bubble)
        case .pasted(let pasted):
            PastedText(id: "\(id)/\(index)", text: pasted)
        case .code(let language, let code):
            CodeBlockView(language: language, code: code)
        }
    }

    /// The bubble: round, and a little less at the corner the message comes from.
    private var bubble: some View {
        UnevenRoundedRectangle(topLeadingRadius: Tokens.Radius.sheet, bottomLeadingRadius: Tokens.Radius.sheet, bottomTrailingRadius: Tokens.Space.s5, topTrailingRadius: Tokens.Radius.sheet, style: .continuous)
            .fill(theme.accent.opacity(0.16))
    }
}

/// The quote a message replies to: a bar in the accent and up to two lines.
private struct QuoteInset: View {
    let text: String
    @Environment(\.pieceTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s8) {
            Capsule().fill(theme.accent).frame(width: 3)
            Text(text).scaledFont(13).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Copy.chatReplyQuoted())
        .accessibilityValue(text)
    }
}

/// The names of the files that came with a message, as chips.
private struct AttachedNames: View {
    let paths: [String]

    var body: some View {
        FlowLayout(spacing: Tokens.Space.s6) {
            ForEach(paths, id: \.self) { path in
                Label { Text((path as NSString).lastPathComponent).lineLimit(1) } icon: { Glyph(.fileText, size: 12) }
                    .scaledFont(13).foregroundStyle(.secondary)
                    .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s6)
                    .background(Capsule().fill(Color(.secondarySystemBackground)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A text pasted into a message: its size, and the text itself when it is opened.
private struct PastedText: View {
    let id: String
    let text: String
    @Environment(\.feedOpened) private var opened
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = opened.isOpen(id)
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { opened.set(id, open: open == false) }
            } label: {
                HStack(spacing: Tokens.Space.s10) {
                    Glyph(.fileText, size: 15, bold: true).foregroundStyle(.white).frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.tile).fill(Color(Tokens.Attachment.log)))
                    VStack(alignment: .leading, spacing: Tokens.Space.none) {
                        Text(Copy.dictationPastedText()).scaledFont(14, weight: .semibold).lineLimit(1)
                        Text(PasteSummary(text).stats).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: Tokens.Space.s12)
                    Glyph(open ? .chevronUp : .chevronDown, size: 11).foregroundStyle(.secondary)
                }
                .padding(Tokens.Space.s8)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? Copy.pieceExpanded() : Copy.pieceCollapsed())
            if open {
                ScrollView(.horizontal) { Text(text).codeFont(12).fixedSize().padding(Tokens.Space.s10).textSelection(.enabled) }
                    .frame(maxHeight: 220)
            }
        }
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(Color(.secondarySystemBackground)))
    }
}

/// An answer of the agent: its markdown, and under it Copy, the time and what the turn that ended on it says of itself. The text can be selected; VoiceOver reads the message as one thing, with who wrote it.
private struct AgentMessage: View {
    let id: String
    let text: String
    let time: Int?
    let summary: TurnSummary?
    let who: String
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        // one element cannot open the links in its words: each is an action of it
        let links = voiceOver ? messageLinks(in: text) : []
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            PhoneMarkdownView(text: text, key: id)
            MessageFooter(text: text, time: time, summary: summary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // one element: who wrote it, then the words (what is selectable and what the footer offers stay for those who see the screen)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(who)
        .accessibilityValue(plainText(of: text))
        .accessibilityAction(named: Copy.chatCopyMessage()) { UIPasteboard.general.string = text }
        .accessibilityActions {
            ForEach(links, id: \.url) { link in
                Button(Copy.phoneChatOpenLink(title: link.title)) { UIApplication.shared.open(link.url) }
            }
        }
    }
}

/// The message being written. It reads its own text, so an update evaluates this view and neither its row nor the conversation; the cursor takes the footer's height, so the answer does not grow when it ends and the footer takes its place.
private struct StreamingAnswer: View {
    let streamed: StreamedMessage

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            PhoneMarkdownView(text: streamed.text, key: "streaming", ended: false)
            Text("\u{258D}").foregroundStyle(.secondary).frame(height: MessageFooter.height, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Under an answer: Copy (as it was written, or as plain text from its menu), the time and the turn's summary.
private struct MessageFooter: View {
    static let height: CGFloat = 44
    let text: String
    let time: Int?
    let summary: TurnSummary?
    @State private var copied = false

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            Menu {
                Button(Copy.chatCopyAsMarkdown()) { copy(text) }
                Button(Copy.chatCopyAsPlainText()) { copy(plainText(of: text)) }
            } label: {
                Glyph(copied ? .check : .copy, size: 15).foregroundStyle(copied ? Color.green : Color.secondary).frame(width: 44, height: Self.height)
            } primaryAction: { copy(text) }
                .accessibilityLabel(Copy.chatCopyMessage())
            if let time { Text(Date(ms: time), format: .dateTime.hour().minute()).scaledFont(12).monospacedDigit().foregroundStyle(.secondary) }
            if let summary { Text(summary.text()).scaledFont(12).foregroundStyle(.secondary) }
            Spacer(minLength: Tokens.Space.none)
        }
        .frame(minHeight: Self.height)
        .padding(.leading, -Tokens.Space.s14)
    }

    private func copy(_ words: String) {
        UIPasteboard.general.string = words
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// A run of the agent's steps: the Mac's card, with what is open in it kept in `FeedOpened`, outside the cell (cells are reused). It is its own view so that opening a step evaluates the runs and no other row.
private struct RunRow: View {
    let id: String
    let group: ToolGroup
    let work: WorkState?
    let model: ConversationModel
    @Environment(\.feedOpened) private var opened
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning

    var body: some View {
        // a run that works carries no steps: they are read here, from the model, so a step does not draw the cell again (and measure it, when the card's height is the same)
        let steps = work == nil ? group : currentGroup
        ChatToolGroupView(
            id: id, group: steps, live: work?.live == true || steps.runningSubagents > 0, waiting: work?.waiting ?? false, since: work?.since,
            flipped: Binding(get: { opened.keys(of: id) }, set: { opened.replace(row: id, with: $0) }))
            // the steps open to the run they are in, for "See all" to find them again
            .environment(\.feedRowId, id)
    }

    private var currentGroup: ToolGroup {
        for case .tools(let rowId, let group) in model.rows where rowId == id { return group.showing(reasoning: showsReasoning) }
        return group
    }
}

import CarrierCore
import CarrierUI
import SwiftUI

// Replying to a part of the conversation: a selection in the agent's text floats a pill (Reply, Copy, and ⋯ with a new session and another agent), the footer of a message has a
// Reply button, and what was picked is one line in the message box that goes at the start of the message (`CarrierCore/Chat/QuotedReply.swift`).

/// What a text view reports of its selection: the words and where its pill stands, in the content of the feed: `at.x`, and `at.y` of the line it sits over, or under when `below`.
struct SelectedWords: Equatable {
    let text: String
    let at: CGPoint
    let below: Bool
}

/// Which text the Reply pill floats over: one at a time, whatever the other texts still hold selected. A click anywhere but on the pill lets go of it; the selection
/// that ends in a text takes it again. (A text view keeps its selection when another is clicked, so asking each text alone left a pill over every one.)
@MainActor @Observable final class ReplyPill {
    static let shared = ReplyPill()
    private(set) var owner: UUID?
    private(set) var words: SelectedWords?
    /// Whether the pointer is on the pill, so the click that presses it does not let go of it first.
    var overPill = false
    @ObservationIgnored private var monitor: Any?

    private init() {
        // typing in the box, a shortcut, Escape or a click away: the selection is not what the person is doing any more
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { event in
            MainActor.assumeIsolated { ReplyPill.shared.letGoUnlessPressed() }
            return event
        }
    }

    private func letGoUnlessPressed() { if owner != nil, overPill == false { hide() } }

    func show(_ words: SelectedWords?, for id: UUID) {
        if let words {
            // a streaming text reports the same selection at each update: nothing to draw again
            if owner != id || self.words != words { (owner, self.words) = (id, words) }
        } else if owner == id { hide() }
    }

    func hide() { (owner, words, overPill) = (nil, nil, false) }

    /// The text that held the selection is gone (the list let its row go): its pill goes with it.
    func release(_ id: UUID) { if owner == id { hide() } }
}

private struct DrawsReplyPillKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Whether the text is in the feed, whose list draws the Reply pill (`FeedPillHost`); the texts elsewhere (a subagent's, a transcript's) have no pill.
    var drawsReplyPill: Bool {
        get { self[DrawsReplyPillKey.self] }
        set { self[DrawsReplyPillKey.self] = newValue }
    }
}

/// The agent's text; in the feed it tells `ReplyPill` what is selected in it, and the click on a quote lights up the words in it.
struct ReplyableText: View {
    let text: NSAttributedString
    var openFile: (String, FileLinkClick) -> Void
    @Environment(\.feedActions) private var actions
    @Environment(\.feedRowId) private var rowId
    @Environment(\.drawsReplyPill) private var inFeed
    @State private var id = UUID()

    var body: some View {
        // only the row a quote was clicked for reads its state: the others do not draw again for it
        let flash = rowId.flatMap { actions.model?.state(ofRow: $0).flash }
        MarkdownText(text: text, openFile: openFile, flash: flash, onSelect: inFeed ? { words in
            // reported from inside the text view's own update: a state is not changed there
            let id = id
            DispatchQueue.main.async { ReplyPill.shared.show(words, for: id) }
        } : nil)
        .onDisappear { ReplyPill.shared.release(id) }
    }
}

struct SelectionReplyPill: View {
    @Environment(\.feedActions) private var actions
    let words: String
    let done: () -> Void

    var body: some View {
        ReplyPillView(
            reply: actions.canReply ? { actions.reply(words); done() } : nil,
            copy: {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(words, forType: .string)
                done()
            }
        ) { label in
            NativeMenuButton(sections: menu) { label }
        }
    }

    /// A session of its own with these words, and each agent that can take them in this one when it takes messages.
    private func menu() -> [[NativeMenuItem]] {
        let words = words
        let agents = actions.agentsToAsk().map { agent in
            NativeMenuItem(title: agent.name, image: .symbol("cpu"), action: { actions.reply(words, asking: agent); done() })
        }
        let apart = NativeMenuItem(title: Copy.chatReplyNewSession(), image: .symbol("plus.bubble"), action: { actions.newSession(quoting: words); done() })
        guard actions.canReply else { return [[apart]] }
        return [[
            apart,
            NativeMenuItem(
                title: Copy.chatReplyAskAgent(), image: .symbol("cpu"), children: agents,
                disabledReason: agents.isEmpty ? Copy.chatReplyNoAgent() : nil),
        ]]
    }
}

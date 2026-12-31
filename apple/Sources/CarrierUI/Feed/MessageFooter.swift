import CarrierCore
import SwiftUI

/// The three controls of the line under a message, which the line tells its owner the pointer is over (`MessageFooter.controlHover`).
public enum MessageFooterControl: Hashable, Sendable { case copy, reply, fork }

/// What the controls of the line do. A control that is not offered is `nil` and is not drawn: the line under your own message has Copy alone, the one under an
/// answer that cannot be forked has no Fork. `copyPlain` turns Copy into a menu (as Markdown, as plain text) whose own click copies `copy`.
public struct MessageFooterActions {
    public var copy: () -> Void
    public var copyPlain: (() -> Void)?
    public var reply: (() -> Void)?
    public var fork: (() -> Void)?
    /// Whether Fork can be pressed now; when it cannot it is dimmed and keeps its place.
    public var canFork: Bool

    public init(copy: @escaping () -> Void, copyPlain: (() -> Void)? = nil, reply: (() -> Void)? = nil, fork: (() -> Void)? = nil, canFork: Bool = true) {
        self.copy = copy
        self.copyPlain = copyPlain
        self.reply = reply
        self.fork = fork
        self.canFork = canFork
    }
}

/// The line under a message: Copy, Reply and Fork, the time, and for an answer the model that wrote it (with its account's mark) and what the turn says of itself
/// (how long, the tokens). It is always 24 pt tall, so a line that comes into view or goes moves nothing around it, and its parts start at the edge (the left, or the
/// right under the person's own message): a part that is not drawn leaves no gap and is not built, and the ones that are fade in. `parts` says which are drawn
/// (`messageFooterParts` decides it from the settings and the pointer: the whole line, or none of it), so the line keeps no state of its own and a hover evaluates
/// it and not the message above it.
///
/// With VoiceOver on, the buttons stay built, unseen, when the line is not in view (a person who cannot hover has no other way to reach them).
/// `trailing` is the line under the person's own message, which is at the right: the time comes in at the left of the buttons.
/// The time is the caller's (`stamp`): it follows the General format of the app, which is the app's to read.
public struct MessageFooter<Stamp: View>: View {
    static var height: CGFloat { 24 }
    static var controlSize: CGSize { CGSize(width: 26, height: 22) }

    let parts: MessageFooterParts
    let copied: Bool
    let facts: MessageFooterFacts?
    let numbers: FooterNumbers
    let showsDuration: Bool
    let agent: String
    let host: String
    let actions: MessageFooterActions?
    let trailing: Bool
    let controlHover: (MessageFooterControl, Bool) -> Void
    let stamp: Stamp
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        parts: MessageFooterParts, copied: Bool = false, facts: MessageFooterFacts?, numbers: FooterNumbers = .context, showsDuration: Bool = true,
        agent: String, host: String, actions: MessageFooterActions? = nil, trailing: Bool = false, controlHover: @escaping (MessageFooterControl, Bool) -> Void = { _, _ in },
        @ViewBuilder stamp: () -> Stamp
    ) {
        (self.parts, self.copied, self.facts, self.numbers, self.showsDuration, self.agent, self.host) = (parts, copied, facts, numbers, showsDuration, agent, host)
        (self.actions, self.trailing, self.controlHover, self.stamp) = (actions, trailing, controlHover, stamp())
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s14) {
            if trailing {
                // under the person's own message, at the right: the buttons keep the edge and the time comes in at their left
                if parts.contains(.time) { stamp.transition(.opacity) }
                if let actions, parts.contains(.buttons) || voiceOver { controls(actions) }
            } else {
                if let actions, parts.contains(.buttons) || voiceOver { controls(actions) }
                if parts.contains(.time) { stamp.transition(.opacity) }
                if parts.contains(.details), let facts { details(facts).transition(.opacity) }
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height, alignment: trailing ? .trailing : .leading)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: parts)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: copied)
    }

    // MARK: controls

    /// Each control is there when the buttons are in view; with VoiceOver on it is also there, unseen, when they are not.
    @ViewBuilder private func controls(_ actions: MessageFooterActions) -> some View {
        let shown = parts.contains(.buttons)
        HStack(spacing: Tokens.Space.s14) {
            slot(shown) { copyControl(actions) }
            if let reply = actions.reply { slot(shown) { replyControl(reply) } }
            if let fork = actions.fork { slot(shown) { forkControl(fork, enabled: actions.canFork) } }
        }
    }

    @ViewBuilder private func slot<Control: View>(_ shown: Bool, @ViewBuilder _ control: () -> Control) -> some View {
        if shown {
            control().transition(.opacity)
        } else if voiceOver {
            control().opacity(0)
        }
    }

    /// The face of a button of the line; `.bare` gives it the fill under the pointer.
    private func face(_ icon: AppIcon, tint: Color) -> some View {
        Glyph(icon, size: 14).foregroundStyle(tint)
            .frame(width: Self.controlSize.width, height: Self.controlSize.height)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.small))
    }

    @ViewBuilder private func copyControl(_ actions: MessageFooterActions) -> some View {
        let label = face(copied ? .check : .copy, tint: copied ? .green : .secondary)
        Group {
            if let plain = actions.copyPlain {
                Menu {
                    Button(Copy.chatCopyAsMarkdown()) { actions.copy() }
                    Button(Copy.chatCopyAsPlainText()) { plain() }
                } label: { label } primaryAction: { actions.copy() }
                    .menuStyle(.button).menuIndicator(.hidden)
            } else {
                Button { actions.copy() } label: { label }
            }
        }
        .buttonStyle(.carrier(.bare)).fixedSize()
        .onHover { controlHover(.copy, $0) }
        .help(Copy.chatCopyMessage()).accessibilityLabel(Copy.chatCopyMessage())
    }

    private func replyControl(_ run: @escaping () -> Void) -> some View {
        Button(action: run) { face(.reply, tint: .secondary) }
            .buttonStyle(.carrier(.bare)).fixedSize()
            .onHover { controlHover(.reply, $0) }
            .help(Copy.chatReplyToMessage()).accessibilityLabel(Copy.chatReplyToMessage())
    }

    private func forkControl(_ run: @escaping () -> Void, enabled: Bool) -> some View {
        Button(action: run) { face(.gitBranch, tint: .secondary) }
            .buttonStyle(.carrier(.bare)).fixedSize()
            .disabled(enabled == false)
            .onHover { controlHover(.fork, $0) }
            .help(enabled ? Copy.chatForkFromHere() : Copy.chatForkWhenIdle()).accessibilityLabel(Copy.chatForkFromHere()).accessibilityHint(enabled ? "" : Copy.chatForkWhenIdle())
    }

    // MARK: details

    /// The model as a chip, then how long and the tokens in one line. An account that was given an icon, a color or a label says so in the chip; one with none shows the model alone.
    private func details(_ facts: MessageFooterFacts) -> some View {
        let line = facts.line(numbers: numbers, duration: showsDuration)
        return HStack(spacing: Tokens.Space.s10) {
            if let model = facts.model { chip(model, full: facts.fullModel).layoutPriority(1) }
            if let line {
                Text(line).scaledFont(12).foregroundStyle(Color.secondary.opacity(0.8)).lineLimit(1).truncationMode(.tail)
                    .help(facts.breakdown)
            }
        }
    }

    private func chip(_ model: String, full: String?) -> some View {
        let identity = ProviderIdentityStore.shared.identity(of: agent, host: host)
        return Badge {
            HStack(spacing: Tokens.Space.s5) {
                if identity != .none {
                    AccountMark(account: agent, host: host, size: 11)
                    if let label = identity.label {
                        Text(label).fontWeight(.semibold)
                        Text("·")
                    }
                }
                Text(model).lineLimit(1).truncationMode(.middle)
            }
        }
        .help([identity.label == nil ? nil : agent, full ?? model].compactMap { $0 }.joined(separator: " · "))
    }
}

extension MessageFooter where Stamp == EmptyView {
    /// A line with no time: the one a turn leaves when it has no answer to hang from.
    public init(
        parts: MessageFooterParts, copied: Bool = false, facts: MessageFooterFacts?, numbers: FooterNumbers = .context, showsDuration: Bool = true,
        agent: String, host: String, actions: MessageFooterActions? = nil, trailing: Bool = false, controlHover: @escaping (MessageFooterControl, Bool) -> Void = { _, _ in }
    ) {
        self.init(parts: parts, copied: copied, facts: facts, numbers: numbers, showsDuration: showsDuration, agent: agent, host: host, actions: actions, trailing: trailing, controlHover: controlHover) { EmptyView() }
    }
}

import CarrierCore
import SwiftUI

/// What an alert is about: its color and, unless the caller gives another, its symbol.
public enum AlertVariant: CaseIterable {
    case neutral, info, success, warning, error

    var color: Color {
        switch self {
        case .neutral: .gray
        case .info: Color(Tokens.Accent.system)
        case .success: Color(Tokens.Status.done)
        case .warning: Color(Tokens.Status.attention)
        case .error: Color(Tokens.Status.failed)
        }
    }

    var icon: AppIcon {
        switch self {
        case .neutral, .info: .info
        case .success: .checkCircle
        case .warning: .warning
        case .error: .octagonWarning
        }
    }
}

/// A card's face: a flat fill with a fine edge, or the glass of a `workCard`. Either way the variant's tint is painted by the card, so it stays when
/// the window is not in front.
public enum AlertSurface: CaseIterable {
    case solid, glass
}

extension EnvironmentValues {
    /// The face of the alerts inside: glass over the message box, solid everywhere else.
    @Entry public var alertSurface = AlertSurface.solid
}

/// The one thing the app tells the person with: a symbol on a tile, a title, a line and the ways out. The ways out sit at the end, or under the
/// text when there is no room beside it. `plain()` is the same with no card, for a panel, a list or a sidebar.
public struct AlertView: View {
    let variant: AlertVariant
    let icon: AppIcon?
    let title: String?
    let line: String?
    let action: (title: String, run: () -> Void)?
    let other: (title: String, run: () -> Void)?
    let actionIcon: AppIcon?
    @Environment(\.alertSurface) private var surface
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var copied = false
    // what the modifiers below set
    private var mediaView: AnyView?
    private var actionsView: AnyView?
    private var footerView: AnyView?
    private var hintText: String?
    private var tagText: String?
    private var maxLines: Int?
    private var copyRun: (() -> Void)?
    private var closing: (name: String, run: () -> Void)?
    private var tapRun: (() -> Void)?
    private var carded = true

    public init(
        _ variant: AlertVariant = .neutral,
        icon: AppIcon? = nil,
        title: String? = nil,
        line: String? = nil,
        action: (title: String, run: () -> Void)? = nil,
        other: (title: String, run: () -> Void)? = nil,
        actionIcon: AppIcon? = nil
    ) {
        self.variant = variant
        self.icon = icon
        self.title = title
        self.line = line
        self.action = action
        self.other = other
        self.actionIcon = actionIcon
    }

    /// The account's mark, or anything else of the caller's, before the title.
    public func media(@ViewBuilder _ content: () -> some View) -> Self { with { $0.mediaView = AnyView(content()) } }

    /// Buttons the two ways out cannot say (one that loads, is off, has a shortcut or help, or several of a kind), before them; secondary unless they say otherwise.
    public func actions(@ViewBuilder _ content: () -> some View) -> Self { with { $0.actionsView = AnyView(content()) } }

    /// Under everything, starting where the title does: the options of a question, a refusal.
    public func footer(@ViewBuilder _ content: () -> some View) -> Self { with { $0.footerView = AnyView(content()) } }

    public func hint(_ text: String?) -> Self { with { $0.hintText = text } }
    /// Not `tag`: SwiftUI's own would win over it.
    public func tagged(_ word: String?) -> Self { with { $0.tagText = word } }
    public func detailLines(_ count: Int?) -> Self { with { $0.maxLines = count } }

    /// A Copy details button that says Copied for a moment; `run` puts the details on the pasteboard.
    public func copyDetails(_ run: (() -> Void)?) -> Self { with { $0.copyRun = run } }

    /// An × at the end.
    public func dismiss(_ name: String, _ run: @escaping () -> Void) -> Self { with { $0.closing = (name, run) } }

    /// The text is a button.
    public func onTap(_ run: (() -> Void)?) -> Self { with { $0.tapRun = run } }

    /// No card and no tile: one quiet line with its buttons.
    public func plain() -> Self { with { $0.carded = false } }

    private func with(_ change: (inout Self) -> Void) -> Self {
        var copy = self
        change(&copy)
        return copy
    }

    private var hasActions: Bool { action != nil || other != nil || actionsView != nil || copyRun != nil || closing != nil }
    /// Where the text starts: what goes under the header lines up with it.
    private var indent: CGFloat { (carded ? 28 : 14) + Tokens.Space.s12 }

    public var body: some View {
        let stacked = VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            header
            if let footerView { footerView.padding(.leading, indent) }
        }
        Group {
            if carded {
                stacked.padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s12).modifier(AlertFace(variant: variant, surface: surface))
            } else {
                stacked
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private var header: some View {
        if hasActions {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Space.s12) {
                    mark
                    words
                    buttons
                }
                VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                    HStack(spacing: Tokens.Space.s12) {
                        mark
                        words
                    }
                    // two long ones do not fit side by side in a card or a sidebar (Spanish): they stack
                    ViewThatFits(in: .horizontal) {
                        buttons
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) { buttonList }.fixedSize()
                    }
                    .padding(.leading, indent)
                }
            }
        } else {
            HStack(spacing: Tokens.Space.s12) {
                mark
                words
            }
        }
    }

    @ViewBuilder private var mark: some View {
        if carded {
            Glyph(icon ?? variant.icon, size: 15).foregroundStyle(variant.color)
                .frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: Tokens.Radius.control, style: .continuous).fill(variant.color.opacity(0.18)))
                .accessibilityHidden(true)
        } else {
            Glyph(icon ?? variant.icon, size: 14).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }

    /// The width it asks for is small, so the buttons stay beside it while there is this much room for it, and go under it when there is not.
    /// The least one bounds the height: a window asks its smallest size with no width, and a text wrapped a letter a line pushes it all off screen.
    private var words: some View {
        Group {
            if let tapRun { Button(action: tapRun) { text }.buttonStyle(.plain) } else { text }
        }
        // at an accessibility text size 120 pt is a word of a few letters a line: the buttons go under the words sooner
        .frame(minWidth: typeSize.isAccessibilitySize ? 220 : 120, idealWidth: 180, maxWidth: .infinity, alignment: .leading)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            if title != nil || tagText != nil {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s8) {
                    if let mediaView { mediaView }
                    if let title { Text(title).scaledFont(13, weight: .medium).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                    if let tagText {
                        Badge(tagText)
                    }
                }
            }
            if let line {
                let detail = Text(line).scaledFont(carded ? 13 : 12).foregroundStyle(.secondary).lineSpacing(Tokens.Space.s2).lineLimit(maxLines).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                // a text that is a button is not selectable: the click is the point
                if tapRun == nil { detail.textSelection(.enabled) } else { detail }
            }
            if let hintText { Text(hintText).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var buttons: some View { HStack(spacing: Tokens.Space.s6) { buttonList }.fixedSize() }

    @ViewBuilder private var buttonList: some View {
        if let actionsView { actionsView.buttonStyle(.carrier(.secondary)) }
        if let copyRun {
            Button {
                copyRun()
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.3))
                    copied = false
                }
            } label: { Label(copied ? Copy.pieceCopied() : Copy.pieceCopyDetails(), icon: copied ? .check : .copy) }
                .buttonStyle(.carrier(.ghost, tint: .primary))
        }
        if let action {
            Button(action: action.run) {
                if let actionIcon { Label(action.title, icon: actionIcon) } else { Text(action.title) }
            }
            .buttonStyle(.carrier(.secondary))
        }
        if let other { Button(other.title, action: other.run).buttonStyle(.carrier(.ghost, tint: .primary)) }
        if let closing { IconButton(icon: .close, name: closing.name, action: closing.run) }
    }
}

/// The card behind an alert: flat or glass, with the variant's color as a faint wash and, when flat, a faint edge.
private struct AlertFace: ViewModifier {
    let variant: AlertVariant
    let surface: AlertSurface

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: surface == .glass ? WorkCard.radius : Tokens.Radius.card) }
    private var tint: Color { variant == .neutral ? .clear : variant.color.opacity(0.12) }
    private var edge: Color { variant == .neutral ? Color.primary.opacity(0.08) : variant.color.opacity(0.16) }

    func body(content: Content) -> some View {
        let tinted = content.background(shape.fill(tint))
        switch surface {
        case .solid:
            tinted.background(shape.fill(Color.primary.opacity(0.045))).background(shape.fill(Color.themeWindow)).overlay(shape.strokeBorder(edge, lineWidth: 1))
        case .glass:
            // the card of the conversation's tool calls: its rim of light is the edge
            tinted.workCard()
        }
    }
}

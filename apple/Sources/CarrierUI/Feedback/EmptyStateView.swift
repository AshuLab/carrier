import CarrierCore
import SwiftUI

/// The empty or loading state of a list inside something else (a popover, a card, a picker), where a tile and a title would be too much:
/// one quiet line, with a spinner before it while it loads.
public struct EmptyLine: View {
    let text: String
    var loading: Bool
    var alignment: Alignment

    public init(_ text: String, loading: Bool = false, alignment: Alignment = .center) { (self.text, self.loading, self.alignment) = (text, loading, alignment) }

    public var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            if loading { ProgressView().controlSize(.small) }
            Text(text).scaledFont(12).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(Tokens.Space.s14)
        .frame(maxWidth: .infinity, alignment: alignment)
        .accessibilityElement(children: .combine)
    }
}

/// How much room an empty state takes: a page or a panel of its own, or a corner of something else (a card, a popover, a sidebar).
public enum EmptyStateSize {
    case regular
    /// What a half-height sheet shows: the iPhone's button, sized by its content so it fits.
    case medium
    case compact
}

/// The one empty state: a symbol on a tile, a title, a line and up to two ways out, centred, in that order of weight.
/// Without an icon it is loading: the spinner takes the symbol's place.
public struct EmptyStateView: View {
    let icon: AppIcon?
    let title: String
    let line: String
    /// An optional button under the line, for a state the person can get out of by themselves.
    let action: (title: String, run: () -> Void)?
    /// A second way out, beside the first or under it when the two do not fit.
    let other: (title: String, run: () -> Void)?
    /// The icon before the button's words, and what its tooltip says.
    let actionIcon: AppIcon?
    let actionHelp: String?
    let actionStyle: CarrierButtonStyle.Variant
    /// `compact` and `medium` are sized by their content; `regular` is centred in the space it is given.
    let size: EmptyStateSize
    /// The colour of the tile's symbol: the quiet grey, or orange or red for a state that is a problem.
    let tint: Color
    @State private var shown = false
    // what the modifiers below set
    private var mediaView: AnyView?
    private var footerView: AnyView?
    private var tiled = true
    private var dashed = false

    public init(
        icon: AppIcon,
        title: String,
        line: String,
        action: (title: String, run: () -> Void)? = nil,
        other: (title: String, run: () -> Void)? = nil,
        actionIcon: AppIcon? = nil,
        actionHelp: String? = nil,
        actionStyle: CarrierButtonStyle.Variant = .secondary,
        size: EmptyStateSize = .regular,
        tint: Color = .secondary
    ) {
        self.icon = icon
        self.title = title
        self.line = line
        self.action = action
        self.other = other
        self.actionIcon = actionIcon
        self.actionHelp = actionHelp
        self.actionStyle = actionStyle
        self.size = size
        self.tint = tint
    }

    /// What will be shown is still on its way. It appears after a quarter of a second, so a load that is quick never flashes it.
    public init(loading title: String, line: String, size: EmptyStateSize = .regular) {
        icon = nil
        self.title = title
        self.line = line
        action = nil
        other = nil
        actionIcon = nil
        actionHelp = nil
        actionStyle = .secondary
        self.size = size
        tint = .secondary
    }

    /// Something of the caller's in the symbol's place: a tool's mark, an avatar.
    public func media(@ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.mediaView = AnyView(content())
        return copy
    }

    /// Anything under the ways out: a field, a link, an info button.
    public func footer(@ViewBuilder _ content: () -> some View) -> Self {
        var copy = self
        copy.footerView = AnyView(content())
        return copy
    }

    /// The symbol alone, with no tile behind it.
    public func untiled() -> Self {
        var copy = self
        copy.tiled = false
        return copy
    }

    /// A dashed edge around it: a place something can be dropped into.
    public func outlined() -> Self {
        var copy = self
        copy.dashed = true
        return copy
    }

    private var compact: Bool { size == .compact }
    private var medium: Bool { size == .medium }
    private var large: Bool {
        #if os(iOS)
        size == .regular
        #else
        false
        #endif
    }

    public var body: some View {
        if icon == nil {
            content
                .opacity(shown ? 1 : 0)
                .task {
                    try? await Task.sleep(for: .milliseconds(250))
                    withAnimation(.easeIn(duration: 0.2)) { shown = true }
                }
                .accessibilityElement(children: .combine)
        } else {
            content.accessibilityElement(children: .contain)
        }
    }

    private var content: some View {
        VStack(spacing: Tokens.Space.none) {
            Group { if let mediaView { mediaView } else { tile } }.padding(.bottom, large ? Tokens.Space.s22 : compact ? Tokens.Space.s10 : Tokens.Space.s16)
            Text(title).scaledFont(large ? 24 : medium ? 19 : compact ? 13 : 15, weight: large ? .bold : .semibold).multilineTextAlignment(.center)
            // wraps to as many lines as it needs, whatever height it is given; never narrower than the minimum, or the window's smallest size
            // (asked with no width) would be one word a line
            Text(line).scaledFont(large ? 16 : medium ? 15 : compact ? 12 : 13).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(compact ? Tokens.Space.s2 : Tokens.Space.s4)
                .fixedSize(horizontal: false, vertical: true).frame(minWidth: compact ? 160 : 200, maxWidth: compact ? 300 : 360)
                .padding(.top, large ? Tokens.Space.s10 : compact ? Tokens.Space.s4 : Tokens.Space.s8)
            if let action {
                Group {
                    if large || medium {
                        largeButtons(action)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: Tokens.Space.s8) { buttons(action) }
                            VStack(spacing: Tokens.Space.s8) { buttons(action) }
                        }
                    }
                }
                .padding(.top, large ? Tokens.Space.s24 : compact ? Tokens.Space.s14 : Tokens.Space.s16)
            }
            if let footerView { footerView.padding(.top, compact ? Tokens.Space.s10 : Tokens.Space.s14) }
        }
        .padding(compact || medium ? Tokens.Space.s16 : Tokens.Space.s24)
        .frame(maxWidth: .infinity, minHeight: large ? 440 : nil, maxHeight: compact || medium ? nil : .infinity)
        .overlay {
            if dashed { RoundedRectangle(cornerRadius: Tokens.Radius.panel).strokeBorder(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4])) }
        }
    }

    private var tile: some View {
        Group {
            if let icon {
                Glyph(icon, size: large ? 40 : medium ? 30 : compact ? 16 : 24).foregroundStyle(tint)
            } else {
                ProgressView().controlSize(compact ? .small : .regular)
            }
        }
        .frame(width: large ? 84 : medium ? 64 : compact ? 32 : 48, height: large ? 84 : medium ? 64 : compact ? 32 : 48)
        .background(RoundedRectangle(cornerRadius: large ? Tokens.Radius.sheet : compact ? Tokens.Radius.tile : Tokens.Radius.panel).fill(tint.opacity(tiled ? 0.12 : 0)))
    }

    private func largeButtons(_ action: (title: String, run: () -> Void)) -> some View {
        VStack(spacing: Tokens.Space.s8) {
            Button(action: action.run) {
                Group {
                    if let actionIcon { Label(action.title, icon: actionIcon, size: 18) } else { Text(action.title) }
                }
                .scaledFont(17, weight: .semibold).frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.carrier(.glass, size: .large))
            if let other {
                Button(action: other.run) { Text(other.title).scaledFont(17).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.carrier(.link, size: .large))
            }
        }
        .frame(maxWidth: 330)
    }

    @ViewBuilder private func buttons(_ action: (title: String, run: () -> Void)) -> some View {
        let height: CarrierButtonStyle.Size = compact ? .small : .regular
        Button(action: action.run) {
            if let actionIcon { Label(action.title, icon: actionIcon, size: height.glyph) } else { Text(action.title) }
        }
        .buttonStyle(.carrier(actionStyle, size: height))
        .help(actionHelp ?? "")
        if let other { Button(other.title, action: other.run).buttonStyle(.carrier(.secondary, size: height)) }
    }
}

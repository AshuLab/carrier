import CarrierCore
import SwiftUI

public struct DockNotice: View {
    private let variant: AlertVariant
    private let icon: AppIcon?
    private let title: String
    private let line: String?
    private let action: (title: String, run: () -> Void)?

    private let dismiss: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ variant: AlertVariant = .neutral, icon: AppIcon? = nil, title: String, line: String?, action: (title: String, run: () -> Void)? = nil, dismiss: (() -> Void)? = nil) {
        (self.variant, self.icon, self.title, self.line, self.action, self.dismiss) = (variant, icon, title, line, action, dismiss)
    }

    public init(refusal banner: FailureBanner, retry: (() -> Void)?) {
        self.init(
            banner.warns ? .warning : .error, title: banner.title, line: [banner.detail, banner.hint].compactMap { $0 }.joined(separator: "\n"),
            action: retry.map { (Copy.pieceTryAgain(), $0) })
    }

    public var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(icon ?? variant.icon, size: 14).foregroundStyle(variant == .neutral ? AnyShapeStyle(.secondary) : AnyShapeStyle(variant.color)).accessibilityHidden(true)
            let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Space.s8))
            row {
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    Text(title).fontWeight(.semibold)
                    if let line { Text(line).foregroundStyle(.secondary).textSelection(.enabled) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                if let action { DockButton(title: action.title, action: action.run) }
            }
            if let dismiss { IconButton(icon: .close, name: Copy.dictationDismiss(), action: dismiss) }
        }
        .modifier(DockBar(trailing: action == nil && dismiss == nil ? Tokens.Space.s12 : DockBar.buttonEdge))
    }
}

struct DockButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        #if os(macOS)
        Button(title, action: action).buttonStyle(.carrier(size: .small))
        #else
        Button(action: action) {
            Text(title).scaledFont(13, weight: .medium).padding(.horizontal, Tokens.Space.s10).frame(minHeight: 28)
                .background(Capsule().fill(Color.primary.opacity(0.1))).frame(minHeight: DockBar.height).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        #endif
    }
}

struct DockBar: ViewModifier {
    #if os(macOS)
    static let height: CGFloat = 36
    static let buttonEdge = Tokens.Space.s6
    private static let text: CGFloat = 12
    private static let leading = Tokens.Space.s12
    #else
    static let height: CGFloat = 44
    static let buttonEdge = Tokens.Space.s4
    private static let text: CGFloat = 15
    private static let leading = Tokens.Space.s14
    #endif

    let trailing: CGFloat
    var vertical = Tokens.Space.s6

    func body(content: Content) -> some View {
        content
            .scaledFont(Self.text)
            .padding(.leading, Self.leading).padding(.trailing, trailing).padding(.vertical, vertical)
            .frame(maxWidth: .infinity, minHeight: Self.height)
            .glassSurface(veil: CardGlass.veil, in: RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
            .accessibilityElement(children: .contain)
    }
}

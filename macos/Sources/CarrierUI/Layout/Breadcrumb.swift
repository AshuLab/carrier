import CarrierCore
import SwiftUI

/// The path of the open item as steps, the session's folder first and the item last, each folder a button that goes to it. It collapses to fit: when the steps do not
/// all fit, the first stays, the ones after it go behind a "…" menu, and the last ones stay; the item itself is cut in the middle before it goes.
public struct Breadcrumb: View {
    let crumbs: [Crumb]
    /// A folder step was chosen.
    let go: (Crumb) -> Void

    public init(crumbs: [Crumb], go: @escaping (Crumb) -> Void) { (self.crumbs, self.go) = (crumbs, go) }

    public var body: some View {
        // the first that fits wins: every step, then fewer and fewer; the last is cut where it does not fit
        ViewThatFits(in: .horizontal) {
            row(collapseCrumbs(crumbs, visible: crumbs.count), fixed: true)
            row(collapseCrumbs(crumbs, visible: 5), fixed: true)
            row(collapseCrumbs(crumbs, visible: 4), fixed: true)
            row(collapseCrumbs(crumbs, visible: 3), fixed: true)
            row(collapseCrumbs(crumbs, visible: 3), fixed: false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Copy.explorerPath())
    }

    private func row(_ shown: CollapsedCrumbs, fixed: Bool) -> some View {
        HStack(spacing: Tokens.Space.s3) {
            ForEach(Array(shown.head.enumerated()), id: \.element.id) { index, crumb in
                if index > 0 { separator }
                step(crumb, fixed: fixed)
            }
            if shown.hidden.isEmpty == false {
                separator
                hiddenMenu(shown.hidden)
            }
            ForEach(shown.tail) { crumb in
                separator
                step(crumb, fixed: fixed)
            }
        }
    }

    private var separator: some View { Glyph(.chevronRight, size: 9).foregroundStyle(.tertiary).accessibilityHidden(true) }

    @ViewBuilder private func step(_ crumb: Crumb, fixed: Bool) -> some View {
        let last = crumb.id == crumbs.last?.id
        let title = Text(crumb.title).scaledFont(12, weight: last ? .medium : nil).lineLimit(1).truncationMode(.middle)
        if last {
            // where the person is: not a button
            (fixed ? AnyView(title.fixedSize(horizontal: true, vertical: false)) : AnyView(title.layoutPriority(1)))
                .tooltip(crumb.path.isEmpty ? crumb.title : crumb.path).accessibilityAddTraits(.isHeader)
        } else {
            Button { go(crumb) } label: {
                (fixed ? AnyView(title.fixedSize(horizontal: true, vertical: false)) : AnyView(title))
                    .foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s4).padding(.vertical, Tokens.Space.s2).contentShape(Rectangle())
            }
            .buttonStyle(HoverFillButtonStyle(radius: Tokens.Radius.small))
            .tooltip(crumb.path.isEmpty ? crumb.title : crumb.path)
        }
    }

    private func hiddenMenu(_ hidden: [Crumb]) -> some View {
        Menu {
            ForEach(hidden) { crumb in Button(crumb.title) { go(crumb) } }
        } label: {
            Glyph(.dots, size: 12).foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s4).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(HoverFillButtonStyle(radius: Tokens.Radius.small)).menuIndicator(.hidden).fixedSize()
        .tooltip(hidden.map(\.title).joined(separator: " / "))
        .accessibilityLabel(Copy.explorerPathHidden())
    }
}

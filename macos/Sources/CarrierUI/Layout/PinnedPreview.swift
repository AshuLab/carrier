import CarrierCore
import SwiftUI

/// A sample of what a screen's rows change, pinned under the screen's title (`SectionScreen`'s `pinned`) so it stays while the rows scroll beneath it. Its header says "Preview" and
/// has the control that collapses it; collapsed it is a thin bar with the screen's name and "Show preview". The body has a fixed `height`, so changing a value never moves the rows,
/// and `controls` are the plain small controls under it that put the sample in a state. A screen whose sample has modes puts the control that switches them in the `header`, before
/// the collapse button. Whether it is collapsed is the page's (`collapsed`), shared by its screens and never a preference.
public struct PinnedPreview<Content: View, Controls: View, Header: View>: View {
    let name: String
    @Binding var collapsed: Bool
    let height: CGFloat
    @ViewBuilder var content: Content
    @ViewBuilder var controls: Controls
    @ViewBuilder var header: Header

    public init(
        name: String, collapsed: Binding<Bool>, height: CGFloat, @ViewBuilder content: () -> Content, @ViewBuilder controls: () -> Controls, @ViewBuilder header: () -> Header
    ) {
        (self.name, _collapsed, self.height, self.content, self.controls, self.header) = (name, collapsed, height, content(), controls(), header())
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            HStack(spacing: Tokens.Space.s8) {
                Text(Copy.piecePreview()).scaledFont(11.5, weight: .semibold)
                if collapsed { Text("· \(name)").scaledFont(11.5).foregroundStyle(.secondary) }
                Spacer(minLength: Tokens.Space.s8)
                if collapsed == false { header.scaledFont(11).controlSize(.small) }
                Button { collapsed.toggle() } label: {
                    HStack(spacing: Tokens.Space.s4) {
                        Glyph(.chevronUp, size: 10, bold: true).rotationEffect(.degrees(collapsed ? 180 : 0)).accessibilityHidden(true)
                        Text(collapsed ? Copy.piecePreviewShow() : Copy.piecePreviewHide()).scaledFont(11.5)
                    }
                    .foregroundStyle(.secondary).padding(.horizontal, Tokens.Space.s8).frame(height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.leading, Tokens.Space.s12).padding(.trailing, Tokens.Space.s6).frame(height: 32)
            if collapsed == false {
                SettingsDivider()
                content.frame(maxWidth: .infinity).frame(height: height).clipped().padding(.vertical, Tokens.Space.s8)
                SettingsDivider()
                controls.scaledFont(11).controlSize(.small).padding(.horizontal, Tokens.Space.s12).frame(minHeight: 30, alignment: .leading)
            }
        }
        .settingsCard()
        .accessibilityElement(children: .contain)
    }
}

extension PinnedPreview where Header == EmptyView {
    public init(name: String, collapsed: Binding<Bool>, height: CGFloat, @ViewBuilder content: () -> Content, @ViewBuilder controls: () -> Controls) {
        self.init(name: name, collapsed: collapsed, height: height, content: content, controls: controls, header: { EmptyView() })
    }
}

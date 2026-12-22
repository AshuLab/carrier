import CarrierCore
import CarrierUI
import SwiftUI

/// An unsent New session draft in the sidebar's top Drafts group (ADR 0110).
struct NewSessionDraftRowView: View {
    let draft: NewSessionDraftRow
    var host: HostLabel?
    let delete: () -> Void
    @State private var hovered = false
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.appearanceDensity) private var density
    @Environment(\.textScale) private var textScale
    @Environment(\.pieceTheme) private var theme

    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15

    var body: some View {
        let workspace = draft.workspaceLabel()
        HStack(alignment: .top, spacing: SidebarMetrics.inset) {
            if showsIcon {
                ProjectIcon(
                    base: draft.base, host: draft.host, name: workspace.isEmpty ? Copy.sessionsNew() : workspace,
                    colorKey: projectColorKey(draft.base), working: false, background: false, finished: false, scratch: draft.scratch
                )
                .opacity(0.88)
            }
            VStack(alignment: .leading, spacing: density.sessionLineGap) {
                HStack(spacing: Tokens.Space.s4) {
                    Text(draft.title())
                        .sidebarFont(.item).fontWeight(.regular)
                        .lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    ZStack(alignment: .trailing) {
                        Badge(Copy.sessionDraftBadge(), tone: .warning, icon: .pencil, style: .soft, size: .small)
                            .fixedSize()
                            .opacity(hovered ? 0 : 1)
                        if hovered {
                            IconButton(icon: .trash, name: Copy.chatDraftDelete(), action: delete)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: Self.titleLine)
                }
                .frame(height: Self.titleLine)
                HStack(spacing: Tokens.Space.s4) {
                    HStack(spacing: Tokens.Space.s4) {
                        if workspace.isEmpty == false {
                            Text(workspace).lineLimit(1).layoutPriority(1)
                        }
                        if let branch = draft.branch, draft.scratch == false {
                            if workspace.isEmpty == false { Text("·").layoutPriority(1) }
                            HStack(spacing: Tokens.Space.s3) {
                                Glyph(.gitBranch, size: 11)
                                Text(branch).font(textScale.font(11, design: .monospaced)).lineLimit(1).truncationMode(.tail)
                            }
                        }
                        if let host {
                            HostPill(icon: hostIconImage(host.icon, side: 10, theme: theme), name: host.name, answering: host.notAnswering == false)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .sidebarFont(.detail).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    if showsProviders, let agent = draft.agent {
                        ProviderMarks(names: [agent], host: draft.host)
                    }
                }
                .frame(height: Self.detailLine)
            }
        }
        .padding(.horizontal, showsIcon ? density.sessionRowPadding - Tokens.Space.s2 : SidebarMetrics.inset)
        .padding(.vertical, density.sessionRowPadding)
        .onHover { hovered = $0 }
        .contextMenu {
            Button(role: .destructive, action: delete) { Label(Copy.chatDraftDelete(), systemImage: "trash") }
        }
        .opacity(draft.stale ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([Copy.sessionDraftBadge(), draft.title(), workspace].filter { $0.isEmpty == false }.joined(separator: ", "))
        .accessibilityAction(named: Copy.chatDraftDelete(), delete)
    }
}

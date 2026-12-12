import CarrierCore
import CarrierUI
import SwiftUI

/// Step 4 (3 with Me): the repositories to watch, chosen among the projects of the host that have a GitHub origin (the host refuses any other). Empty is valid: the summary says it is still missing.
struct FleetReposStep: View {
    let facts: FleetFacts
    @Binding var draft: FleetDraft
    let nav: FleetNav
    let looking: Bool
    let checkAgain: () -> Void
    let openProjects: () -> Void
    @State private var query = ""
    /// What the rows take, for the list to be as tall as they are up to 230 pt.
    @State private var rowsHeight: CGFloat = 150
    @Environment(\.pieceTheme) private var theme

    private var shown: [String] { query.isEmpty ? facts.repos : facts.repos.filter { $0.localizedCaseInsensitiveContains(query) } }

    var body: some View {
        FleetStepFrame(icon: .inbox, title: Copy.fleetSetupReposTitle(), lead: Copy.fleetSetupReposLead(), tip: Copy.fleetTipReady(), nav: nav) {
            if facts.repos.isEmpty { none } else { list }
        }
    }

    private var none: some View {
        SettingsGroup(title: "") {
            SettingsTabRow(title: Copy.fleetSetupReposEmptyTitle(), detail: Copy.fleetSetupReposEmptyDetail(), first: true, wrapsDetail: true, leading: AnyView(OnboardingTile { Glyph(.inbox, size: 14) })) {
                VStack(alignment: .trailing, spacing: Tokens.Space.s6) {
                    Button(action: openProjects) { Text(Copy.fleetSetupOpenProjects()) }
                    CheckAgainButton(checking: looking, action: checkAgain)
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            GlassSearchField(text: $query, prompt: Copy.fleetSetupReposSearch())
            SettingsGroup(title: "") {
                if shown.isEmpty {
                    Text(Copy.emptyNoResultsFor(query: query)).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(Tokens.Space.s16)
                } else {
                    // as tall as the rows, and a scroll of 230 pt when they are more
                    ScrollView {
                        VStack(spacing: Tokens.Space.none) {
                            ForEach(Array(shown.enumerated()), id: \.element) { index, repo in row(repo, first: index == 0) }
                        }
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { rowsHeight = $0 }
                    }
                    .frame(height: min(rowsHeight, 230))
                }
            }
            Text(draft.repos.isEmpty ? Copy.fleetSetupReposNone() : Copy.fleetSetupReposChosen(count: draft.repos.count)).scaledFont(11.5).foregroundStyle(.secondary)
                .padding(.horizontal, Tokens.Space.s14)
        }
    }

    private func row(_ repo: String, first: Bool) -> some View {
        let on = draft.repos.contains(repo)
        return Button {
            if on { draft.repos.removeAll { $0 == repo } } else { draft.repos.append(repo) }
        } label: {
            SettingsTabRow(title: repo, detail: projectName(repo) ?? "", first: first, leading: AnyView(checkbox(on))) { EmptyView() }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The name of the project the repository is, when it is not the repository's own.
    private func projectName(_ repo: String) -> String? {
        ProjectsModel.thisMac.rows.first { $0.repo?.lowercased() == repo.lowercased() }.map(\.name).flatMap { $0.lowercased() == repo.lowercased() ? nil : $0 }
    }

    private func checkbox(_ on: Bool) -> some View {
        RoundedRectangle(cornerRadius: Tokens.Radius.tiny).strokeBorder(on ? theme.accent : Color.secondary.opacity(0.6), lineWidth: 1.2)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.tiny).fill(on ? theme.accent.mix(with: .black, by: 0.4) : .clear))
            .overlay { if on { Glyph(.check, size: 10, bold: true).foregroundStyle(.white) } }
            .frame(width: 16, height: 16).accessibilityHidden(true)
    }
}

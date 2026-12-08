import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The results of the shared sheet: the groups of projects and repositories as cards, and what a hovered or chosen row shows.

extension AddProjectSheet {
    @ViewBuilder func resultsList(_ current: ProjectSheetState) -> some View {
        if current.items.isEmpty && hasHostProblems == false {
            emptyState(compact: false).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Tokens.Space.s14) {
                    // the host the sheet acts on that could not be read says so first, under its heading, as the others do; with no rows at all it is all the list holds of it
                    if let problem = model.hostReadProblem {
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            hostHeading(nil)
                            HostProblemCard(problem: problem, host: hostName(nil)) { await retryChosenHost(reconnect: problem.reconnects) }
                        }
                    } else if current.items.isEmpty {
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            hostHeading(nil)
                            emptyState(compact: true)
                        }
                    }
                    ForEach(Array(current.sections.enumerated()), id: \.element.id) { position, section in
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            // each host's projects go under its own heading, the one the sheet acts on first
                            if showsHeading(of: section, at: position, in: current) { hostHeading(section.host) }
                            if let title = section.title {
                                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                    Text(title).sectionLabel()
                                    // where a clone goes is said once for the group, not by each row, so a row does not grow under the pointer
                                    if section.id == "repos" { Text(reposNote).scaledFont(11).foregroundStyle(.secondary).lineLimit(2) }
                                }
                                .padding(.horizontal, Tokens.Space.s10)
                            }
                            if section.id == "path" {
                                // what a pasted address or path answers: one card with the accent button
                                ForEach(section.items) { item in resultCard(item).id(item.id) }
                            } else {
                                // a group is a card with a line between its rows, as in Settings
                                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                                    ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                                        VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                                            if index > 0 { SettingsDivider() }
                                            resultRow(item, highlighted: highlightedId == item.id)
                                            if item.problem != nil, highlightedId == item.id || hoveredId == item.id { destinationLine(item) }
                                        }
                                        .id(item.id)
                                        // the row and its line are one hover region, so the pointer can go down to Change… and the switch; Return stays with the chosen row
                                        .onHover { inside in
                                            if inside { hoveredId = item.id } else if hoveredId == item.id { hoveredId = nil }
                                        }
                                    }
                                }
                                .padding(Tokens.Space.s4)
                                .settingsCard()
                            }
                        }
                    }
                    unreachableHosts
                }
                .padding(.horizontal, Tokens.Space.s16)
                .padding(.vertical, Tokens.Space.s14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Nothing to list: a folder or nothing that matches, as the host answered (a compact one sits under a host's heading, beside the cards of the hosts that could not be read).
    private func emptyState(compact: Bool) -> some View {
        let emptyQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return EmptyStateView(
            icon: emptyQuery ? .folder : .search,
            title: emptyQuery ? Copy.projectsSheetNoProjects() : Copy.projectsNothingMatches(),
            // dropping a folder from Finder is only for the server that is this Mac
            line: emptyQuery
                ? (model.hostIsHere ? Copy.projectsSheetEmptyLine() : Copy.projectsSheetEmptyLineRemote())
                : Copy.projectsSheetNoMatchLine(),
            compact: compact
        )
    }

    /// Whether a section starts with its host's heading: the first of each host's, unless the card of the host's problem already has it above.
    func showsHeading(of section: ProjectSheetSection, at position: Int, in current: ProjectSheetState) -> Bool {
        if position == 0 { return model.hostReadProblem == nil || section.host != nil }
        return current.sections[position - 1].host != section.host
    }

    /// The other hosts the list shows that could not be read.
    var unreachableRows: [ServerRow] {
        showAll ? hostRows.filter { $0.isChosen == false && others[$0.id]?.problem != nil } : []
    }

    /// Whether any host, the one the sheet acts on or another, could not be read.
    var hasHostProblems: Bool { model.hostReadProblem != nil || unreachableRows.isEmpty == false }

    /// A host whose projects could not be read says so under its own heading, so a missing host is not a host with no projects.
    @ViewBuilder var unreachableHosts: some View {
        ForEach(unreachableRows) { row in
            if let problem = others[row.id]?.problem {
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    hostHeading(row.id)
                    HostProblemCard(problem: problem, host: row.title) { await retryOtherHost(row.id, reconnect: problem.reconnects) }
                }
            }
        }
    }

    /// The answer to a pasted address or path, before anything is made: the tile, the name, public or private, the description or the folder, where a clone will be
    /// saved with Change… for this clone only, and the sheet's one accent button.
    private func resultCard(_ item: ProjectSheetResult) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s12) {
                ProjectIcon(tile: item.tile)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(item.title).scaledFont(14, weight: .semibold).lineLimit(1).truncationMode(.tail)
                        if let chip = item.chip { StatusChip(text: chip, tint: .secondary) }
                    }
                    if item.detail.isEmpty == false {
                        Text(item.detail)
                            .scaledFont(12, design: item.kind.isRepository ? .default : .monospaced)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(item.kind.isRepository ? .tail : .middle)
                    }
                }
                Spacer(minLength: 8)
                if item.checking { ProgressView().controlSize(.small).accessibilityLabel(Copy.projectsSheetCheckingRepo()) }
                Button(item.actionTitle) { activate(item) }
                    .buttonStyle(PrimaryCapsuleButtonStyle())
                    .disabled(item.isEnabled == false)
            }
            destinationLine(item, inset: 0)
        }
        .padding(Tokens.Space.s14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsCard()
        .accessibilityElement(children: .contain)
    }

    private func resultRow(_ item: ProjectSheetResult, highlighted: Bool) -> some View {
        HoverRow(
            action: { activate(item) },
            fill: highlighted ? theme.accent.opacity(0.16) : nil
        ) { hovering in
            HStack(spacing: Tokens.Space.s12) {
                // a folder that is gone is a grey tile, whatever the row is doing
                ProjectIcon(tile: item.tile).environment(\.rowActive, item.isMissing == false)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(item.title)
                            .scaledFont(13, weight: .medium)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if let chip = item.chip { StatusChip(text: chip, tint: .secondary) }
                        // what asks for the person is orange, never red
                        if let attention = item.attention { StatusChip(text: attention, tint: .orange) }
                    }
                    Text(item.detail)
                        .scaledFont(11, design: item.kind.isRepository ? .default : .monospaced)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(item.kind.isRepository ? .tail : .middle)
                }
                Spacer(minLength: 8)
                if item.trailing.isEmpty == false {
                    Text(item.trailing).scaledFont(11).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
                }
                actionBadge(item.actionTitle, shown: item.kind.isRepository || item.isMissing || ((hovering || highlighted) && item.isEnabled))
            }
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s8)
        }
        .focused($focusedRowId, equals: item.id)
        .disabled(item.isEnabled == false)
        .accessibilityLabel(item.accessibilityLabel())
        .accessibilityHint(item.isEnabled ? item.actionTitle : "")
        .accessibilityAddTraits(highlighted ? .isSelected : [])
    }

    /// Where a clone goes, with Change… to change it for this clone only; a repository the login cannot see says so in orange instead.
    @ViewBuilder private func destinationLine(_ item: ProjectSheetResult, inset: Double = Tokens.Space.s10) -> some View {
        if let problem = item.problem {
            ProblemLine(text: problem).padding(.horizontal, inset).padding(.bottom, Tokens.Space.s4)
        } else if let destination = item.destination, case .cloneRepo(let repo, _) = item.kind {
            HStack(spacing: Tokens.Space.s8) {
                Text(destination.line)
                    .scaledFont(11, design: .monospaced)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(destination.parent + "/" + repo)
                if destination.canChoose {
                    Button(Copy.projectsChange()) { browse(.cloneParent(repo: repo), from: destination.parent) }
                        .buttonStyle(SecondaryCapsuleButtonStyle())
                        .accessibilityLabel(Copy.projectsCloneChooseWhere(repo: repo))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, inset).padding(.bottom, Tokens.Space.s4)
        }
    }

    /// The quiet word of a row's action: a project's shows on hover or when the row is chosen, a repository's always; it keeps its place when it is not shown.
    private func actionBadge(_ title: String, shown: Bool) -> some View {
        Text(title)
            .scaledFont(11, weight: .semibold)
            .foregroundStyle(.secondary)
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s3)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
            .opacity(shown ? 1 : 0)
            .accessibilityHidden(true)
    }

    // MARK: Drop Veil

    var dropVeil: some View {
        VStack(spacing: Tokens.Space.s4) {
            Glyph(.folderPlus, size: 22).foregroundStyle(.tint)
            Text(mode.actsAtOnce ? Copy.projectsDropAddTitle() : Copy.projectsDropUseTitle()).scaledFont(14, weight: .semibold)
            Text(mode.actsAtOnce ? Copy.projectsDropAddDetail() : Copy.projectsDropUseDetail()).scaledFont(12).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card).fill(.tint.opacity(0.14)))
        .glassSurface(material: .ultraThinMaterial, flat: .clear, in: RoundedRectangle(cornerRadius: Tokens.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.card).strokeBorder(.tint, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
        .padding(Tokens.Space.s8)
        .allowsHitTesting(false)
        .transition(.opacity)
    }
}

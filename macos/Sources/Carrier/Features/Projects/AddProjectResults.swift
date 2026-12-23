import CarrierCore
import CarrierUI
import SwiftUI

// The list of the shared sheet: the groups of projects and repositories as cards, and what takes their place while they are read, when a host or GitHub cannot be asked and when there is nothing.

extension AddProjectSheet {
    @ViewBuilder func resultsList(_ current: ProjectSheetState) -> some View {
        if let empty = current.empty, empty != .noProjects {
            fullEmpty(empty, notice: current.notice)
        } else {
            groups(current)
        }
    }

    private func groups(_ current: ProjectSheetState) -> some View {
        let repos = current.sections.first { $0.id == "repos" }
        let typedPath = expandedSheetPath(query, home: model.home) != nil
        // nothing has arrived yet: the shape of the rows keeps their place
        let readingProjects = model.loaded == false && model.hostReadProblem == nil && typedPath == false && current.sections.contains { $0.id == "projects" } == false
        // with none read yet, or none listed for what was typed while more pages are on their way
        let readingRepos = repos == nil && loadingRepos && (model.repositories.isEmpty || current.sections.isEmpty) && typedPath == false
        // not lazy: ↑ and ↓ scroll to a row of a card that may not be in sight yet
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                // the host the sheet acts on that could not be read says so first, where its projects would be
                actingHostProblem
                ForEach(current.sections.filter { $0.id != "repos" }) { section in
                    PickerSectionLabel(section.title, note: section.note)
                    card(section.items, typed: section.id == "path")
                }
                if readingProjects {
                    PickerSectionLabel(Copy.projectsSheetProjects())
                    skeletons(3)
                }
                if current.empty == .noProjects, let empty = current.empty {
                    PickerSectionLabel(Copy.projectsSheetProjects())
                    EmptyStateView(icon: .folder, title: empty.title(), line: empty.line(mode: mode), size: .compact).settingsCard()
                }
                unreachableHosts
                if repos != nil || readingRepos || current.notice != nil {
                    PickerSectionLabel(Copy.projectsGitHub(), note: repos?.note, busy: loadingRepos ? Copy.projectsSheetLoadingRepos() : nil)
                    if let notice = current.notice { githubCard(notice).padding(.bottom, Tokens.Space.s8) }
                    if let repos { card(repos.items, total: current.allRepositoriesCount) } else if readingRepos { skeletons(4) }
                }
            }
            .padding(.horizontal, Tokens.Space.s16)
            .padding(.bottom, Tokens.Space.s14)
        }
    }

    /// No project and no repository, or none that matches what was typed: the whole list says so, with the ways out. A host that could not be read keeps its card above, since
    /// what is said to be missing is only what the others answered; the two then scroll together.
    @ViewBuilder private func fullEmpty(_ empty: ProjectSheetEmpty, notice: String?) -> some View {
        if model.hostReadProblem != nil || hosts.listed.contains(where: { others[$0]?.problem != nil }) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    actingHostProblem
                    unreachableHosts
                    emptyState(empty, size: .compact)
                    if let notice { githubCard(notice) }
                }
                .padding(.horizontal, Tokens.Space.s16)
                .padding(.bottom, Tokens.Space.s14)
            }
        } else {
            VStack(spacing: Tokens.Space.none) {
                emptyState(empty, size: .regular)
                if let notice { githubCard(notice).padding(Tokens.Space.s16) }
            }
        }
    }

    private func emptyState(_ empty: ProjectSheetEmpty, size: EmptyStateSize) -> EmptyStateView {
        if case .noMatch(let name) = empty {
            let clear = (title: Copy.projectsClearSearch(), run: { query = "" })
            return EmptyStateView(
                icon: .search, title: empty.title(), line: empty.line(mode: mode),
                action: name.map { name in (Copy.projectsSheetNewNamed(name: name), { startNewProject(name) }) } ?? clear,
                other: name == nil ? nil : clear, actionStyle: name == nil ? .secondary : .primary, size: size)
        }
        return EmptyStateView(
            icon: .folderPlus, title: empty.title(), line: empty.line(mode: mode),
            action: (Copy.projectsOpenFolder(), { browse(.openFolder(mode)) }),
            other: (Copy.projectsNewProjectEllipsis(), { startNewProject("") }), actionStyle: .primary, size: size)
    }

    private func githubCard(_ notice: String) -> some View {
        RetryCard(title: Copy.projectsSheetGithubProblem(), line: notice, button: Copy.projectsBrowseTryAgain()) { await readRepositories() }
    }

    /// The host the sheet acts on, when it could not be read: its heading and card.
    @ViewBuilder private var actingHostProblem: some View {
        if let problem = model.hostReadProblem {
            hostHeading(nil)
            HostProblemCard(problem: problem, host: hostName(nil)) { await retryChosenHost(reconnect: problem.reconnects) }
        }
    }

    /// The other hosts the list shows that could not be read, each under its own heading, so a missing host is not a host with no projects.
    @ViewBuilder private var unreachableHosts: some View {
        ForEach(hostRows.filter { hosts.listed.contains($0.id) }) { row in
            if let problem = others[row.id]?.problem {
                hostHeading(row.id)
                HostProblemCard(problem: problem, host: row.title) { await retryOtherHost(row.id, reconnect: problem.reconnects) }
            }
        }
    }

    private func skeletons(_ count: Int) -> some View {
        PickerCard(count: count) { SkeletonRow(variant: $0, compact: true).padding(.horizontal, Tokens.Space.s10) }
    }

    /// `typed` is what a pasted address or path answers, which says its action on an accent capsule; `total` adds "Show all N repositories" after the rows.
    private func card(_ items: [ProjectSheetResult], typed: Bool = false, total: Int? = nil) -> some View {
        PickerCard(count: items.count + (total == nil ? 0 : 1)) { index in
            if index < items.count {
                resultRow(items[index], typed: typed)
            } else if let total {
                showAllRow(total)
            }
        }
    }

    private func showAllRow(_ total: Int) -> some View {
        HoverRow(action: { showAllRepositories() }, fill: highlightedId == ProjectSheetState.showAllStop ? theme.accent.opacity(0.16) : nil) { _ in
            Text(Copy.projectsSheetShowAll(count: total)).scaledFont(12).foregroundStyle(.tint).frame(maxWidth: .infinity).padding(.vertical, Tokens.Space.s8)
        }
        .id(ProjectSheetState.showAllStop)
    }

    private func resultRow(_ item: ProjectSheetResult, typed: Bool) -> some View {
        let highlighted = highlightedId == item.id
        // a repository with no description still has its second line
        let detail = item.problem ?? (item.detail.isEmpty && item.kind.isRepository ? Copy.projectsSheetNoDescription() : item.detail)
        let isPath = item.problem == nil && item.kind.detailIsPath
        return HoverRow(
            action: {
                highlightedId = item.id
                activate(item)
            },
            fill: highlighted ? theme.accent.opacity(0.16) : nil
        ) { _ in
            HStack(spacing: Tokens.Space.s12) {
                // a folder that is gone is a grey tile, whatever the row is doing; Scratch's is the dashed one of its sessions
                Group {
                    if item.kind == .scratch {
                        ProjectIcon(initials: "", color: ProjectIcon.scratchColor, scratch: true)
                    } else {
                        ProjectIcon(tile: item.tile, images: ProjectsHostsModel.shared.existing(forHost: item.host ?? actingHost)?.iconImages)
                    }
                }
                .environment(\.rowActive, item.isMissing == false)
                VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                    HStack(spacing: Tokens.Space.s6) {
                        Text(item.title).scaledFont(13, weight: .medium).lineLimit(1).truncationMode(.tail)
                        if item.isCurrent { Badge(Copy.projectsSheetCurrent(), tone: .accent) }
                        if let chip = item.chip { Badge(chip, tone: .neutral) }
                        // what asks for the person is orange, never red
                        if let attention = item.attention { Badge(attention, tone: .warning) }
                        if let host = item.hostName { Badge(host, tone: .neutral) }
                    }
                    Text(detail)
                        .scaledFont(11, design: isPath ? .monospaced : .default)
                        .foregroundStyle(item.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                        .lineLimit(1)
                        .truncationMode(isPath ? .middle : .tail)
                }
                Spacer(minLength: Tokens.Space.s8)
                if item.checking { ProgressView().controlSize(.small).accessibilityLabel(Copy.projectsSheetCheckingRepo()) }
                if item.trailing.isEmpty == false {
                    Text(item.trailing).scaledFont(11).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
                }
                if item.isMissing {
                    Badge(item.actionTitle).accessibilityHidden(true)
                } else if typed {
                    Badge(item.actionTitle, tone: .accent, style: .solid).opacity(item.isEnabled ? 1 : 0.4).accessibilityHidden(true)
                }
                Text(verbatim: "↵").scaledFont(12).foregroundStyle(.tint).opacity(highlighted && item.isEnabled ? 1 : 0).accessibilityHidden(true)
            }
            .padding(.horizontal, Tokens.Space.s10)
            .padding(.vertical, Tokens.Space.s8)
        }
        .id(item.id)
        // the field holds the keyboard, not each row: ↑ and ↓ choose, so Tab on its way to Change… leaves the chosen row alone
        .focusable(false)
        .disabled(item.isEnabled == false)
        .accessibilityLabel(item.accessibilityLabel())
        .accessibilityHint(item.isEnabled ? item.actionTitle : "")
        .accessibilityAddTraits(highlighted ? .isSelected : [])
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

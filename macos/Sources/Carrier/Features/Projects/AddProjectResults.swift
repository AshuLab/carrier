import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The results of the shared sheet: the groups of projects and repositories as cards, and what a hovered or chosen row shows.

extension AddProjectSheet {
    @ViewBuilder func resultsList(_ current: ProjectSheetState) -> some View {
        if current.items.isEmpty {
            let emptyQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            EmptyStateView(
                icon: emptyQuery ? .folder : .search,
                title: emptyQuery ? Copy.projectsSheetNoProjects() : Copy.projectsNothingMatches(),
                line: emptyQuery
                    ? Copy.projectsSheetEmptyLine()
                    : Copy.projectsSheetNoMatchLine()
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Tokens.Space.s14) {
                    ForEach(current.sections) { section in
                        VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                            if let title = section.title {
                                Text(title)
                                    .sectionLabel()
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
                                            if item.destination != nil, highlightedId == item.id || hoveredId == item.id { destinationLine(item) }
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
                }
                .padding(.horizontal, Tokens.Space.s16)
                .padding(.vertical, Tokens.Space.s14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                        if item.watching { Glyph(.eye, size: 11, label: Copy.projectsSheetWatching()).foregroundStyle(.teal) }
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
            VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                HStack(spacing: Tokens.Space.s8) {
                    Text(destination.line)
                        .scaledFont(11, design: .monospaced)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(destination.parent + "/" + repo)
                    if destination.canChoose {
                        Button(Copy.projectsChange()) { chooseParent(for: repo, current: destination.parent) }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                            .accessibilityLabel(Copy.projectsCloneChooseWhere(repo: repo))
                    }
                    Spacer(minLength: 0)
                }
                if let watch = item.watch, let newSession { watchChoice(watch, newSession) }
            }
            .padding(.horizontal, inset).padding(.bottom, Tokens.Space.s4)
        }
    }

    /// "Let Carrier watch this repo": on by default, a choice of the plan acted on once the first message was prepared; off, with the reason, when it cannot be on.
    private func watchChoice(_ watch: ProjectSheetWatch, _ newSession: NewSessionModel) -> some View {
        let on = watch.problem == nil && newSession.watch
        return HStack(spacing: Tokens.Space.s8) {
            Toggle(Copy.projectsLetWatchRepo(), isOn: Binding(get: { on }, set: { newSession.watch = $0 }))
                .toggleStyle(.switch).controlSize(.small).scaledFont(11)
                .disabled(watch.problem != nil)
            if let reason = watch.problem { ProblemLine(text: reason, size: 11, announces: false) }
            Spacer(minLength: 0)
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

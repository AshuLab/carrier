import CarrierCore
import CarrierUI
import SwiftUI

/// The first screen of Watching: one group of rows, as Projects' list is, with no line of column titles. Each repo is a row with the project's tile and a dot for its
/// health, `owner/name`, under it the project that has it and what its last check said, at the right what it has in flight and a chip when it has its own extra reviewers or none, and a chevron that opens its screen.
/// The order is `watchingOrder`; with nothing watched the screen is an empty state. Watch a project and Check now are the toolbar's.
struct WatchingListScreen: View {
    let rows: [RepoRow]
    /// The name of the project that has the repo as its `origin`; nil when none does.
    let projectName: (RepoRow) -> String?
    let open: (RepoRow) -> Void
    let watch: () -> Void

    /// The title of the group of rows.
    static var group: String { Copy.watchingGroupRepositories() }

    var body: some View {
        SettingsGroup(id: "repositories", title: rows.isEmpty ? "" : Self.group) {
            if rows.isEmpty {
                EmptyStateView(
                    icon: .inbox, title: Copy.watchingEmptyTitle(),
                    line: Copy.watchingEmptyLine(),
                    action: (title: Copy.watchingWatchProject(), run: watch), actionIcon: .plus, actionStyle: .accentGlass
                )
                .frame(minHeight: 260)
            } else {
                ForEach(rows) { row in
                    WatchingRowView(row: row, projectName: projectName(row)) { open(row) }
                }
            }
        }
    }
}

/// A repo of the list.
private struct WatchingRowView: View {
    let row: RepoRow
    let projectName: String?
    let open: () -> Void
    @Environment(\.textScale) private var scale

    var body: some View {
        Button(action: open) {
            HStack(spacing: Tokens.Space.s12) {
                tile
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(title).lineLimit(1).truncationMode(.middle)
                    detail.scaledFont(11).lineLimit(1).truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                chips
                Glyph(.chevronRight, size: 13, bold: true).foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .padding(.vertical, Tokens.Space.s10).frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Copy.watchingOpensRepo())
    }

    /// The project (or that there is none) and what the last check said, which is red when GitHub refused the repo.
    private var detail: Text {
        let project = Text(verbatim: (projectName ?? Copy.watchingNoProject()) + " \u{00B7} ").foregroundStyle(.secondary)
        let line = Text(row.line).foregroundStyle(row.health == .error ? Color.red : .secondary)
        return Text("\(project)\(line)")
    }

    /// What the repo has in flight and whether it has its own reviewers, as chips; none when it has neither (or nobody knows what is in flight: Carrier is stopped).
    @ViewBuilder private var chips: some View {
        let epics = row.epics.flatMap { $0.isNone ? nil : $0 }
        if epics != nil || row.extras != .sameAsEverywhere {
            HStack(spacing: Tokens.Space.s4) {
                if row.extras == .ownList { StatusChip(text: Copy.watchingChipOwnReviewers(), tint: .secondary) }
                if row.extras == .noExtras { StatusChip(text: Copy.watchingChipNoReviewers(), tint: .secondary) }
                if let epics {
                    if epics.needsYou > 0 { StatusChip(text: Copy.watchingNeedsYou(count: epics.needsYou), tint: .orange) }
                    if epics.running > 0 { StatusChip(text: Copy.watchingRunning(count: epics.running), tint: .green) }
                    if epics.queued > 0 { StatusChip(text: Copy.watchingQueued(count: epics.queued), tint: .blue) }
                }
            }
            .fixedSize()
        }
    }

    /// The owner dim, the name in bold.
    private var title: AttributedString {
        var owner = AttributedString(row.owner + "/")
        owner.foregroundColor = Color.secondary
        var repo = AttributedString(row.repo)
        repo.font = scale.font(13, weight: .semibold)
        return owner + repo
    }

    /// The project's icon (the repo's own letters when none has it), with the repo's health as a dot on its corner.
    private var tile: some View {
        ZStack(alignment: .bottomTrailing) {
            ProjectIcon(repo: row.name, name: row.repo, colorKey: projectColorKey(row.name))
            Circle().fill(color).frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Color(nsColor: .windowBackgroundColor), lineWidth: 1.5))
                .offset(x: 3, y: 3)
        }
        .accessibilityElement().accessibilityLabel(health)
    }

    private var color: Color {
        switch row.health {
        case .ok: .green
        case .error: .red
        case .unknown: .gray
        }
    }

    private var health: String {
        switch row.health {
        case .ok: Copy.watchingHealth(which: .ok)
        case .error: Copy.watchingHealth(which: .error)
        case .unknown: Copy.watchingHealth(which: .unknown)
        }
    }
}

/// Watch a project: the Projects that have a GitHub origin and are not watched yet, searched by name or repository; a click watches it. A project it cannot watch
/// is there, off, with the reason. Add project… opens the sheet that chooses where to work, where a folder is added or a repository cloned.
struct WatchPicker: View {
    let choices: [WatchChoice]
    let carrierFolder: String
    let watch: (String) -> Void
    let addProject: () -> Void
    @State private var query = ""

    private var shown: [WatchChoice] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard needle.isEmpty == false else { return choices }
        return choices.filter { $0.project.name.lowercased().contains(needle) || ($0.project.repo ?? "").lowercased().contains(needle) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            TextField("", text: $query, prompt: Text(Copy.watchingSearchProjects())).accessibilityLabel(Copy.watchingSearchProjects()).settingsField(icon: .search)
            if shown.isEmpty {
                Text(choices.isEmpty ? Copy.watchingEveryWatched() : Copy.watchingNoMatch()).scaledFont(12).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, Tokens.Space.s18)
            } else {
                ScrollView {
                    VStack(spacing: Tokens.Space.none) {
                        ForEach(shown) { choice in row(choice) }
                    }
                }
                .frame(maxHeight: 280)
            }
            Divider()
            HStack(spacing: Tokens.Space.s8) {
                Button(action: addProject) { Text(Copy.watchingAddProject()) }.buttonStyle(SecondaryCapsuleButtonStyle())
                Text(Copy.watchingCloneOrOpen()).scaledFont(11).foregroundStyle(.secondary)
            }
        }
        .padding(Tokens.Space.s12).frame(width: 360)
    }

    private func row(_ choice: WatchChoice) -> some View {
        Button {
            if let repo = choice.project.repo, choice.canWatch { watch(repo) }
        } label: {
            HStack(spacing: Tokens.Space.s10) {
                ProjectIcon(tile: choice.project.tile, imageFolder: carrierFolder)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(choice.project.name).lineLimit(1)
                    Text(choice.reason ?? choice.project.repo ?? "").scaledFont(11).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
            }
            .padding(.vertical, Tokens.Space.s6).padding(.horizontal, Tokens.Space.s6).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            .opacity(choice.canWatch ? 1 : 0.5)
        }
        .buttonStyle(.plain).disabled(choice.canWatch == false)
        .accessibilityHint(choice.canWatch ? Copy.watchingWatchesIt() : (choice.reason ?? ""))
    }
}

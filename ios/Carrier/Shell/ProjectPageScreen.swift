import CarrierCore
import CarrierUI
import SwiftUI

/// A project's page, pushed from the Projects list: the Mac's page in the phone's grouped lists (docs/macos/projects.md). A compact New session button at the top right, the header (tile, name, server and repository), then Location, Sessions, New sessions
/// and, for a git project, Worktrees and disk. It is read only in this version: the New sessions rows say their values and change nothing, and the only thing sent to the server is Check again, which asks it to measure.
/// The data is the Mac's own model: the `ProjectsModel` of the project's server, the one the picker holds, and its `ProjectRefsModel` for the disk.
struct ProjectPageScreen: View {
    let route: ProjectRoute
    let servers: PhoneServers
    let list: SessionsList
    let picker: NewSessionPicker
    @Environment(\.openURL) private var openURL
    @State private var newSession = false
    @State private var checked: CheckButton.Phase = .idle

    private var project: PickerProject? { picker.sections.flatMap(\.projects).first { $0.id == route.id } }
    private var answers: Bool { picker.sections.first { $0.id == project?.host }?.answers ?? false }

    var body: some View {
        Group {
            if let project, let model = picker.projectsModel(for: project.host) {
                page(project, model)
            } else {
                // the server stopped listing the project: nothing to show but the way back
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // no title in the bar: the name is the header's, and a long one in the bar's own title squeezes the New session button to its icon
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
    }

    private func page(_ project: PickerProject, _ model: ProjectsModel) -> some View {
        let row = project.row
        let layout = ProjectPage(for: row)
        let refs = model.refs(of: row.path)
        return ScrollViewReader { proxy in List {
            header(project)
            notice(project)
            Section { location(project, model) } header: { title(Copy.projectsLocation()) }
            Section {
                NavigationLink(value: ProjectSessionsRoute(id: project.id)) {
                    HStack {
                        Text(Copy.phoneProjectSessionsOf())
                        Spacer(minLength: Tokens.Space.s8)
                        Text("\(sessionsOfProject(project, in: list.allRows).count)").foregroundStyle(.secondary).monospacedDigit()
                    }
                }
            } header: { title(Copy.phoneSessionsTitle()) }
            newSessions(row, layout)
            if layout.git { worktrees(project, model, refs) } else { Section { EmptyView() } footer: { Text(Copy.phoneProjectLeftForMac()) } }
        }
        .listStyle(.insetGrouped)
        // fixture mode's `--fixture-project-at disk` scrolls to the Worktrees and disk group once it has what to show
        .task(id: refs.reply(nil) != nil) {
            guard servers.fixtureMode, servers.script.projectAt == "disk", refs.reply(nil) != nil else { return }
            try? await Task.sleep(for: .milliseconds(300))
            proxy.scrollTo("disk", anchor: .center)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { newSessionButton(project) }
                .sharedBackgroundVisibility(.hidden)
        }
        .sheet(isPresented: $newSession) { NewSessionFlow(servers: servers, starting: (project.host, row.path, nil)).themed() }
        // the figures the host has are read when the page opens, and again when its server comes back; nothing is measured until Check again asks
        .task(id: route.id + (answers ? "+" : "-")) {
            guard answers else { return }
            await model.refreshDisk(.read, of: [row.path])
            guard layout.git else { return }
            refs.enter()
            await refs.load(nil)
            await model.followMeasuring(of: row.path)
        }
        }
    }

    // MARK: - The top

    /// The compact accent button at the top right, where the Sessions tab has its pill: it opens the new session on this project, with the picker skipped.
    private func newSessionButton(_ project: PickerProject) -> some View {
        Button { newSession = true } label: {
            // an icon and a text of its own: a `Label` in a bar keeps only its icon
            HStack(spacing: Tokens.Space.s4) {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                Text(Copy.phoneNewSessionTitle()).scaledFont(14, weight: .semibold).lineLimit(1)
            }
            .foregroundStyle(.white).padding(.horizontal, Tokens.Space.s12).padding(.vertical, Tokens.Space.s6)
            .background(Capsule().fill(Color.accentColor))
        }
        .buttonStyle(.plain)
        .disabled(ProjectNewSession(row: project.row, hostDown: answers == false).isEnabled == false)
    }

    private func header(_ project: PickerProject) -> some View {
        let row = project.row
        return Section {
            HStack(spacing: Tokens.Space.s16) {
                ProjectTileView(tile: row.tile, side: 64)
                VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                    // a long name is cut in the page; it never pushes the buttons of the bar
                    Text(row.name).font(.system(size: 26, weight: .bold)).lineLimit(2).truncationMode(.tail)
                    HStack(spacing: Tokens.Space.s6) {
                        Circle().fill(answers ? Color.sessionDone : Color(Tokens.Status.attention)).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text([project.hostName, row.repo].compactMap { $0 }.joined(separator: " · ")).lineLimit(2)
                    }
                    .scaledFont(13).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
        .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: Tokens.Space.s4, bottom: Tokens.Space.s8, trailing: Tokens.Space.s4))
    }

    /// What is wrong before anything else: the server does not answer (the page shows what it last said), or the folder is not on it any more.
    @ViewBuilder private func notice(_ project: PickerProject) -> some View {
        if answers == false {
            Section { Label(Copy.projectsDetailHostDown(host: project.hostName), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention)) }
        } else if project.row.status != .ready {
            Section { Label(Copy.projectsDetailFolderGone(host: project.hostName), systemImage: "exclamationmark.triangle").scaledFont(14).foregroundStyle(Color(Tokens.Status.attention)) }
        }
    }

    // MARK: - Location

    /// Where the folder is, as text, and the GitHub repository, which opens. Reveal in Finder only makes sense on that Mac, so the phone has none.
    @ViewBuilder private func location(_ project: PickerProject, _ model: ProjectsModel) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
            Text(Copy.projectsFolder()).scaledFont(16, weight: .medium)
            Text(project.row.path).codeFont(13).foregroundStyle(.secondary).textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        if let repo = project.row.repo, let url = URL(string: "https://github.com/\(repo)") {
            Button { openURL(url) } label: {
                HStack(spacing: Tokens.Space.s8) {
                    Text(Copy.projectsGitHub()).scaledFont(16, weight: .medium).foregroundStyle(.primary)
                    Spacer(minLength: Tokens.Space.s8)
                    Text(repo).codeFont(13).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Copy.projectsOpenGitHub())
            .accessibilityValue(repo)
        }
    }

    // MARK: - New sessions

    /// What a session started here begins with, as values: nothing is written from the phone yet, so no row has a chevron or a switch.
    private func newSessions(_ row: ProjectRow, _ layout: ProjectPage) -> some View {
        let values = ProjectNewSessionValues(row)
        return Section {
            valueRow(Copy.projectsOffer(), Copy.projectsOfferDetail(name: row.name), values.offered)
            valueRow(Copy.projectsStartsWith(), Copy.projectsStartsWithDetail(), values.startsWith)
            if layout.git {
                valueRow(Copy.projectsWorkIn(), Copy.projectsWorkInDetail(), values.workIn)
                valueRow(Copy.projectsBaseBranch(), Copy.projectsBaseBranchDetail(), values.baseBranch)
            }
        } header: { title(Copy.projectsNewSessionsHere()) }
    }

    /// A group's title as the prototype draws it: small, semibold and upper case.
    private func title(_ text: String) -> some View {
        Text(text).scaledFont(12, weight: .semibold).foregroundStyle(.secondary).textCase(.uppercase)
    }

    private func valueRow(_ title: String, _ detail: String, _ value: String) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(title).scaledFont(16, weight: .medium)
                Text(detail).scaledFont(12.5).foregroundStyle(.secondary)
            }
            .layoutPriority(1)
            Spacer(minLength: Tokens.Space.s8)
            Text(value).scaledFont(15).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.trailing).frame(maxWidth: 150, alignment: .trailing).layoutPriority(2)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Worktrees and disk

    private static func color(_ id: String) -> Color {
        switch RefCategory(rawValue: id) {
        case .sessions: .teal
        case .epics: .orange
        case .other: .pink
        case nil: .accentColor
        }
    }

    /// Read only: the total and when the server measured it, the bar, the main clone and one row for each category, as the Mac's summary shows them. Check again asks the server to measure anew.
    private func worktrees(_ project: PickerProject, _ model: ProjectsModel, _ refs: ProjectRefsModel) -> some View {
        let folder = hostFolder(project.row.path, home: model.home)
        let figure = model.disk[folder]
        let parts = refs.diskParts()
        let phase: CheckButton.Phase = refs.checkingAgain ? .checking : checked
        return Section {
            TickingTimeline(every: 60) { context in
                totalRow(bytes: refs.total() ?? figure?.bytes, detail: diskTotalWords(figure, measuring: model.measuring.contains(folder), now: context.date))
            }
            .id("disk")
            if diskShares(parts.map { ($0.id, $0.bytes) }).isEmpty == false {
                DiskBarView(shares: diskShares(parts.map { ($0.id, $0.bytes) }), color: Self.color)
                    .listRowInsets(EdgeInsets(top: Tokens.Space.s8, leading: Tokens.Space.s16, bottom: Tokens.Space.s8, trailing: Tokens.Space.s16))
            }
            if let problem = refs.problem {
                Text(problem).scaledFont(14).foregroundStyle(Color(Tokens.Status.attention))
            } else if parts.isEmpty {
                ForEach(0..<3, id: \.self) { SkeletonRow(variant: $0) }.accessibilityHidden(true)
            } else {
                ForEach(parts) { part in partRow(part, main: refs.main) }
            }
        } header: {
            HStack {
                title(Copy.projectsWorktreesTitle())
                Spacer(minLength: Tokens.Space.s8)
                CheckButton(skin: .text, phase: phase) { check(refs) }.textCase(nil).disabled(answers == false || refs.checkingAgain)
            }
        } footer: {
            Text(Copy.phoneProjectLeftForMac())
        }
    }

    private func check(_ refs: ProjectRefsModel) {
        Task {
            await refs.checkAgain(nil)
            checked = refs.checkFailed ? .failed : .done
            try? await Task.sleep(for: .seconds(2))
            checked = .idle
        }
    }

    private func totalRow(bytes: Int?, detail: String) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(Copy.projectsTotal()).scaledFont(16, weight: .medium)
                Text(detail).scaledFont(12.5).foregroundStyle(.secondary)
            }
            Spacer(minLength: Tokens.Space.s8)
            Text(bytes.map(formatDiskSize) ?? "—").scaledFont(16, weight: .semibold).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    /// The main clone (its branch, and "Main clone") or a category (its name, and what it holds), with its colour and size at the end.
    private func partRow(_ part: DiskPart, main: ProjectRef?) -> some View {
        HStack(spacing: Tokens.Space.s12) {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(part.category?.title() ?? main?.branch ?? "main").scaledFont(16, weight: .medium)
                Text(part.words ?? Copy.projectsWorktreeMainClone()).scaledFont(12.5).foregroundStyle(.secondary)
            }
            Spacer(minLength: Tokens.Space.s8)
            HStack(spacing: Tokens.Space.s6) {
                Circle().fill(Self.color(part.id)).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(part.bytes > 0 ? formatDiskSize(part.bytes) : "—").scaledFont(14).monospacedDigit().foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The bar of a project's disk: one segment for each part, as wide as its share, in the colour of its dot.
private struct DiskBarView: View {
    let shares: [DiskShare]
    let color: (String) -> Color

    var body: some View {
        GeometryReader { geometry in
            let room = geometry.size.width - CGFloat(shares.count - 1)
            HStack(spacing: Tokens.Space.s1) {
                ForEach(shares) { share in color(share.id).frame(width: max(2, room * share.fraction)) }
            }
            .frame(width: geometry.size.width, alignment: .leading)
            .clipShape(Capsule())
        }
        .frame(height: 9).accessibilityHidden(true)
    }
}

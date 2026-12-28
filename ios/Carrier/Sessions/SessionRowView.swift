import CarrierCore
import CarrierUI
import SwiftUI

/// A session in the list: the project as a tile with nothing on it (no ring, no badge, no dot), the title, under it the agents it used, the project, the branch when it is on one and the server when the list mixes them, and
/// at the right the state as a pill (`SessionPill`: Needs you filled, Working and Done tinted, else a plain age). It is solid: the controls above it are the glass.
/// `note` is the line an archived session adds (when the clock deletes it); `tag` says an archived session found by a search is archived.
struct SessionRowView: View {
    let row: SessionRow
    /// The server to say after the place, as a pill: only when the person has two or more.
    var host: HostLabel?
    let now: Date
    var note: String?
    var tag = false
    @Environment(\.dynamicTypeSize) private var typeSize
    // what the row shows, as the Mac's sidebar has it (Settings › Sessions list)
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowBranch) private var showsBranch
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.sidebarRowAge) private var showsAge
    @AppStorage(Preference.sidebarRowPullRequest) private var showsPullRequest
    @AppStorage(Preference.sidebarRowDiff) private var showsDiff
    private static let attention = Color(Tokens.Status.attention)
    private static let tileSide: CGFloat = 38

    private var activeDraft: SessionDraftRecord? {
        guard let draft = row.draft, draft.isEmpty == false else { return nil }
        return draft
    }

    var body: some View {
        let parts = SessionRowParts(icon: showsIcon, branch: showsBranch, providers: showsProviders, age: showsAge, pullRequest: showsPullRequest, diff: showsDiff)
        let content = SessionRowContent(row, showsWorkspace: true, parts: parts, now: now)
        let pill = sessionPill(row, now: now)
        HStack(alignment: .center, spacing: Tokens.Space.s12) {
            if content.showsIcon { tile }
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                // with accessibility sizes the pill goes under the title, or it leaves it no room
                let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s4)) : AnyLayout(HStackLayout(alignment: .center, spacing: Tokens.Space.s8))
                line {
                    Text(row.title).scaledFont(15, weight: .medium).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    if tag { Badge(Copy.sessionArchivedTag(), style: .outline, size: .small).fixedSize() }
                    if typeSize.isAccessibilitySize == false { Spacer(minLength: Tokens.Space.s4) }
                    if activeDraft != nil {
                        Badge(Copy.sessionDraftBadge(), tone: .warning, icon: .pencil, style: .soft, size: .small).fixedSize()
                    }
                    // switched off, the time goes; what the session waits for stays
                    if case .age = pill, content.age == nil {} else { SessionPillView(pill: pill) }
                }
                if let draft = activeDraft {
                    Text(draft.preview()).scaledFont(12).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    details(content)
                }
                if content.hasThirdLine { work(content) }
                if let note {
                    Text(note).scaledFont(12).foregroundStyle(row.kept ? Self.attention : .secondary).lineLimit(1)
                }
            }
            // under the words in every row: left to the system it starts at the tile's initials, at a place that changes with them
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, Tokens.Space.s2)
        // a server that does not answer keeps its rows as they were, dimmed and with no motion; an archived one is dimmed only among the others, in a search
        .opacity(row.stale ? 0.5 : tag ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(content))
    }

    /// The third line: the branch's pull request (the chat's menu is what opens it) and the lines the session changed.
    private func work(_ content: SessionRowContent) -> some View {
        HStack(spacing: Tokens.Space.s8) {
            if let pr = content.pullRequest { PullRequestChip(number: pr.number, dot: dot(pr.tone), link: nil) }
            if let diff = content.diff { Text(verbatim: "+\(diff.added) −\(diff.removed)").scaledFont(12).monospacedDigit().foregroundStyle(.secondary) }
        }
    }

    private func dot(_ tone: SessionPullRequest.Tone) -> Color {
        switch tone {
        case .open: .green
        case .failing: .red
        case .merged: .purple
        case .quiet: .gray
        }
    }

    private var tile: some View {
        let project = projectTile(name: row.workspace, colorKey: projectColorKey(row.base))
        let color: Color = if case .hashed(let index) = project.color { ProjectIcon.palette[index % ProjectIcon.palette.count] } else { ProjectIcon.palette[0] }
        let initials = if case .initials(let letters) = project.content { letters } else { projectInitials(row.workspace) }
        return ProjectIcon(initials: initials, color: color, scratch: row.scratch, side: Self.tileSide, solid: true)
    }

    private func details(_ content: SessionRowContent) -> some View {
        HStack(spacing: Tokens.Space.s6) {
            if content.providers.isEmpty == false {
                HStack(spacing: Tokens.Space.s2) {
                    ForEach(content.providers.prefix(3), id: \.self) { ProviderMark(name: $0, size: 12) }
                }
            }
            if let workspace = content.workspace { Text(workspace).lineLimit(1).layoutPriority(1) }
            // the base folder is the default and says nothing: only a branch or a scratch folder is information
            if let place = content.place, place != .baseFolder {
                Text("·")
                placeView(place)
            }
            if let host { HostPill(icon: HostGlyph(icon: host.icon, size: 10), name: host.name, answering: host.notAnswering == false).layoutPriority(2) }
            // the still mark of the background processes (never a spinner: a process is no work of the model), with their names where there is room and else their count
            if row.processes.isEmpty == false {
                ViewThatFits(in: .horizontal) {
                    SessionProcessMark(count: row.processes.count, names: row.processNames()).fixedSize(horizontal: true, vertical: false)
                    SessionProcessMark(count: row.processes.count).fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .scaledFont(12).foregroundStyle(.secondary)
    }

    private func placeView(_ place: SessionPlace) -> some View {
        HStack(spacing: Tokens.Space.s3) {
            switch place {
            case .branch(let name):
                Glyph(.gitBranch, size: 11)
                Text(name).lineLimit(1).truncationMode(.middle)
            case .baseFolder, .scratchFolder:
                Glyph(.folder, size: 11)
                Text(place.folderWords() ?? "").lineLimit(1)
            }
        }
    }

    /// What VoiceOver says: the title, the state in words, where it works, the server, the agents and when.
    private func spoken(_ content: SessionRowContent) -> String {
        let state: String? = switch row.turnState {
        case .working: Copy.sessionStatusWorking()
        case .waiting: Copy.sessionNeedsAttention()
        case .idle, .done: row.isWorking ? Copy.sessionWaitingBackground() : row.status == .unread ? Copy.sessionDone() : nil
        }
        let place: String? = switch content.place {
        case .branch(let name)?: name
        case .baseFolder?: nil
        case let folder: folder?.folderWords()
        }
        let age: String? = row.snoozedUntil.map { Copy.sessionSnoozedBack(when: snoozeWhen($0, now: now)) } ?? content.age.map { _ in spokenAge(row.updatedAt, now: now) }
        let server = host.map { Copy.sessionOnHost(name: $0.name) }
        let work: [String?] = [content.pullRequest?.spoken(), content.diff.map { Copy.sessionDiffSpoken(added: $0.added, removed: String($0.removed)) }]
        return ([row.title, tag ? Copy.sessionArchivedTag() : nil, state, row.workspace, place, server, note] + work + [content.processesSpoken()] + content.providers + [age]).compactMap { $0 }.joined(separator: ", ")
    }
}

/// What a session's row says at the right: the pill of its state, or a plain age, or when a snoozed one comes back.
struct SessionPillView: View {
    let pill: SessionPill

    var body: some View {
        switch pill {
        case .needsYou(let text): Badge(text, tone: .warning, style: .solid).fixedSize()
        case .working(let text):
            Badge(tone: .color(RGBA(hex: Tokens.Status.thought.light)), style: .soft) {
                HStack(spacing: Tokens.Space.s4) {
                    ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 10, height: 10).accessibilityHidden(true)
                    Text(text).lineLimit(1)
                }
            }
            .fixedSize()
        case .done(let text): Badge(text, tone: .success).fixedSize()
        case .wake(let text), .age(let text): Text(text).scaledFont(12).monospacedDigit().foregroundStyle(.tertiary).lineLimit(1).fixedSize()
        }
    }
}

/// A server's icon as the glyph the person gave it, or Carrier's mark for the default one.
struct HostGlyph: View {
    let icon: HostIcon
    var size: CGFloat = 16

    var body: some View {
        if let app = icon.appIcon { Glyph(app, size: size) } else { BrandMark().frame(width: size, height: size) }
    }
}

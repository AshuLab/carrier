import AppKit
import CarrierCore
import CarrierUI
import QuartzCore
import SwiftUI

/// A session in the sidebar: the project as an icon (its initials on a colour of its own, in a rounded square) that carries the state,
/// the title and under it where it works, and on the right the age of its last activity over the providers it has used. The two
/// lines on each side have the same height, so the age sits on the title's line and the providers on the second one.
struct SessionRowView: View {
    private let timeChanges = TimeFormatChanges()
    let row: SessionRow
    /// Outside the workspace order the group is not the workspace, so the second line says it.
    let showsWorkspace: Bool
    /// The host to say after the place, as a pill: a remote host's, in a list that mixes hosts; nil in This Mac's rows and where a host's own section says it.
    var host: HostLabel?
    /// Pin and Archive take the age's place while the pointer is on the row. Only the sessions list asks for them: the Archive section draws
    /// this row inside a button, and Settings draws it as a preview.
    var hoverActions = false
    /// The sidebar's list gives its rows room around their lines and the third one, with the pull request; the Archive section keeps them compact.
    var roomy = false
    /// The Archive section's rows: the pointer brings Restore in the age's place, which puts the session back in the list.
    var restores = false
    /// The Snoozed section's rows: the pointer brings Bring back in the time's place, which ends the snooze now.
    var wakes = false
    /// Whether this session is currently focused in the window; draft indicators only show in the sidebar when unfocused (ADR 0110).
    var focused = false
    /// Called when the person discards this session's unsent draft from the sidebar hover actions.
    var onDiscardDraft: (() -> Void)?
    @State private var hovered = false
    /// The Snooze button's popover is open: its buttons stay while the pointer is in it, and not on the row.
    @State private var snoozing = false
    @Environment(SessionActions.self) private var actions
    private let titles = TitleRegeneration.shared
    @AppStorage(Preference.sidebarRowIcon) private var showsIcon
    @AppStorage(Preference.sidebarRowBranch) private var showsBranch
    @AppStorage(Preference.sidebarRowPullRequest) private var showsPullRequest
    @AppStorage(Preference.sidebarRowDiff) private var showsDiff
    @AppStorage(Preference.sidebarRowProviders) private var showsProviders
    @AppStorage(Preference.sidebarRowAge) private var showsAge
    @AppStorage(Preference.appearanceDensity) private var density
    private static let titleLine: CGFloat = 17, detailLine: CGFloat = 15, metaLine: CGFloat = 17
    /// Pin, Snooze and Archive are three buttons of 26 points with the gaps between them; Restore and Bring back are one.
    private static let actionsWidth: CGFloat = 82, restoreWidth: CGFloat = 26
    /// The orange of "Waiting for you" as text: the system's on dark, a deeper one on light, where the system's is too pale to read.
    static let attention = Color(Tokens.Status.attention)
    /// Whether the ring stays on after the agent stops, to go round once more in green when the turn ended unread (`finished`).
    @State private var ringKept = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.textScale) private var textScale
    @Environment(\.pieceTheme) private var theme
    @Environment(\.listMoving) private var listMoving

    private var content: SessionRowContent {
        SessionRowContent(
            row, showsWorkspace: showsWorkspace,
            parts: SessionRowParts(icon: showsIcon, branch: showsBranch, providers: showsProviders, age: showsAge, pullRequest: showsPullRequest, diff: showsDiff), now: Date()
        )
    }

    private var pinned: Bool { row.pinned }

    /// Unsent draft shown in the sidebar only while this session is not focused (ADR 0110).
    private var unfocusedDraft: SessionDraftRecord? {
        guard focused == false, let draft = row.draft, draft.isEmpty == false else { return nil }
        return draft
    }

    private func togglePin() { WindowController.shared.pin(row.key, pinned == false) }

    /// What the host refuses (a session that is working) is told in an alert, as the context menu does.
    private func archive() {
        Task { if let refusal = await archiveAsking(row, actions) { tell(refusal) } }
    }

    /// A session the host cannot restore is told in an alert, as the context menu does.
    private func restore() {
        Task { if let refusal = await actions.restore(row.key) { tell(refusal) } }
    }

    private func wake() { WindowController.shared.snooze(row.key, until: nil) }

    /// Where it works: an icon and its words side by side, as views. Not as one `Text` with the icon inside (`Image(inline:)`): SwiftUI draws
    /// that apart from the row, so while the rows moved (one archived, a state that changed) this line went on its own time, over the title.
    private func place(_ place: SessionPlace) -> some View {
        HStack(spacing: Tokens.Space.s3) {
            switch place {
            case .branch(let name):
                Glyph(.gitBranch, size: 11)
                Text(name).font(textScale.font(11, design: .monospaced)).lineLimit(1).truncationMode(.tail)
            case .baseFolder, .scratchFolder:
                Glyph(.folder, size: 11)
                Text(place.folderWords() ?? "").lineLimit(1)
            }
        }
    }

    /// While the session waits for the person, the word takes the place of the time at the top right (`SessionTimeLabel`); with the time
    /// switched off it is the second line's, where it has always been.
    private func waitsAtTop(_ content: SessionRowContent) -> Bool { row.state == .waiting && content.age != nil }

    /// The same for "Done" (the turn ended and the session has not been opened since): the word takes the place of the time.
    private func doneAtTop(_ content: SessionRowContent) -> Bool { row.status == .unread && content.age != nil }

    @ViewBuilder private func detail(_ content: SessionRowContent) -> some View {
        if row.state == .waiting && waitsAtTop(content) == false {
            Text(Copy.sessionStatusNeedsYou()).fontWeight(.medium).foregroundStyle(Self.attention)
        } else if row.status == .unread && doneAtTop(content) == false {
            Text(Copy.sessionDone()).fontWeight(.medium).foregroundStyle(Color.sessionDone)
        } else if let draft = unfocusedDraft {
            Text(draft.preview()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
        } else {
            // the workspace keeps its words and the place gives way, as the end of one line did
            HStack(spacing: Tokens.Space.s4) {
                if let workspace = content.workspace {
                    Text(workspace).lineLimit(1).layoutPriority(1)
                    if content.place != nil { Text("·").layoutPriority(1) }
                }
                if let placed = content.place { place(placed) }
                if let host { HostPill(icon: hostIconImage(host.icon, side: 10, theme: theme), name: host.name, answering: host.notAnswering == false) }
            }
            .foregroundStyle(.secondary)
        }
    }

    /// The time at the top right (`SessionTimeLabel`).
    private func ageOrStopwatch(_ content: SessionRowContent) -> some View { SessionTimeLabel(row: row, age: content.age) }

    /// The age, or the two buttons while the pointer is on the row. The age stays in the layout, hidden, so the column does not change its width as they come in.
    private func ageSlot(_ content: SessionRowContent) -> some View {
        let buttons = (hoverActions || restores || wakes) && (hovered || snoozing) && listMoving == false
        return ZStack(alignment: .trailing) {
            HStack(spacing: Tokens.Space.s4) {
                if unfocusedDraft != nil {
                    Badge(Copy.sessionDraftBadge(), tone: .warning, icon: .pencil, style: .soft, size: .small).fixedSize()
                }
                if unfocusedDraft == nil || waitsAtTop(content) || doneAtTop(content) {
                    ageOrStopwatch(content)
                }
            }
            .opacity(buttons ? 0 : 1)
            if buttons {
                HStack(spacing: Tokens.Space.s2) {
                    if restores {
                        hoverButton(.undo, Copy.sessionRestore(), restore)
                    } else if wakes {
                        hoverButton(.undo, Copy.sessionUnsnooze(), wake)
                    } else {
                        if unfocusedDraft != nil, let onDiscardDraft {
                            hoverButton(.trash, Copy.sessionDraftDiscard(), onDiscardDraft)
                        }
                        hoverButton(pinned ? .pinOff : .pin, pinned ? Copy.sessionUnpin() : Copy.sessionPin(), togglePin)
                        hoverButton(.clock, Copy.sessionSnooze(), why: snoozeBlock(row)) { snoozing = true }
                            .popover(isPresented: $snoozing, arrowEdge: .bottom) {
                                SnoozeMenu { date in
                                    snoozing = false
                                    WindowController.shared.snooze(row.key, until: date)
                                }
                            }
                        hoverButton(.archive, Copy.sessionArchive(), why: archiveBlock(row), archive)
                    }
                }
                .transition(.opacity)
            }
        }
        .sidebarFont(.detail).monospacedDigit().lineLimit(1).frame(height: Self.titleLine)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        // room for the buttons even while they are hidden, so the title does not move as the pointer comes in
        .frame(minWidth: restores || wakes ? Self.restoreWidth : hoverActions ? Self.actionsWidth : nil, alignment: .trailing)
    }

    var body: some View {
        let content = content
        // the third line, with the pull request and the lines changed, only where the list has room for it and the session has either
        let third = roomy && content.hasThirdLine
        HStack(alignment: .top, spacing: SidebarMetrics.inset) {
            if content.showsIcon {
                ProjectIcon(
                    base: row.base, host: row.host, name: row.workspace, colorKey: projectColorKey(row.base), working: row.isWorking && row.stale == false, background: row.isWorking && row.turnState != .working && row.stale == false,
                    finished: ringKept && !row.isWorking, scratch: row.scratch
                )
            }
            VStack(alignment: .leading, spacing: roomy ? density.sessionLineGap : SidebarMetrics.lineGap) {
                HStack(spacing: Tokens.Space.s4) {
                    RollingTitle(text: titles.title(of: row), waiting: titles.waiting.contains(row.key))
                        // one weight in every state: a title that changes it is redrawn apart from its row while the row travels
                        .sidebarFont(.item).fontWeight(.regular)
                    Spacer(minLength: 4)
                    ageSlot(content)
                }
                .frame(height: Self.titleLine)
                HStack(spacing: Tokens.Space.s4) {
                    detail(content).sidebarFont(.detail).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 4)
                    // the still mark of the background processes is always here, before the providers; with a third line the providers go down to it
                    if content.processes > 0 { SessionProcessMark(count: content.processes) }
                    if third == false { ProviderMarks(names: content.providers, host: row.host) }
                }
                .frame(height: Self.detailLine)
                if third {
                    HStack(spacing: Tokens.Space.s8) {
                        SessionWorkPill(pr: content.pullRequest, diff: content.diff)
                        Spacer(minLength: 4)
                        ProviderMarks(names: content.providers, host: row.host)
                    }
                    .frame(height: Self.metaLine)
                }
            }
        }
        .padding(.horizontal, content.showsIcon ? (roomy ? density.sessionRowPadding - Tokens.Space.s2 : density.rowPadding) : SidebarMetrics.inset).padding(.vertical, roomy ? density.sessionRowPadding : density.rowPadding)
        .onChange(of: row.isWorking, initial: true) { _, working in if working { ringKept = true } }
        .onChange(of: row.status) { old, new in
            guard old == .working, ringKept else { return }
            // a turn that ended unread gets one fast green lap; anything else (it waits for the person, or they are looking at it) drops the ring now
            guard new == .unread, reduceMotion == false else { ringKept = false; return }
            Task { try? await Task.sleep(for: .seconds(1.2)); ringKept = false }
        }
        .onHover { hovered = $0 }
        .sessionContextMenu(row, inWindow: hoverActions)
        .hoverCard { SessionPeekView(card: sessionPeek(row, now: Date())) }
        // a host that does not answer keeps its rows as they were, dimmed and with no motion
        .opacity(row.stale ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(content))
        // the buttons are drawn on hover only: VoiceOver reaches the same two here
        .accessibilityAction(named: pinned ? Copy.sessionUnpin() : Copy.sessionPin()) { if hoverActions { togglePin() } }
        .accessibilityAction(named: Copy.sessionArchive()) { if hoverActions && archiveBlock(row) == nil { archive() } }
        .accessibilityAction(named: Copy.sessionRestore()) { if restores { restore() } }
        .accessibilityAction(named: Copy.sessionUnsnooze()) { if wakes { wake() } }
        .accessibilityAction(named: Copy.sessionSnooze()) { if hoverActions && snoozeBlock(row) == nil { snoozing = true } }
        .accessibilityAction(named: Copy.sessionDraftDiscard()) { if unfocusedDraft != nil { onDiscardDraft?() } }
    }

    /// `why` is what keeps the button off: it is the tooltip then, and what VoiceOver reads after the name.
    private func hoverButton(_ symbol: AppIcon, _ title: String, why: String? = nil, _ action: @escaping () -> Void) -> some View {
        IconButton(icon: symbol, name: title, enabled: why == nil, why: why, action: action).foregroundStyle(.secondary)
    }

    /// What the row says aloud: the title, the state in words (the icon draws it), where it works, the providers and "5 minutes ago",
    /// the background processes and the parts the person switched off left out.
    private func label(_ content: SessionRowContent) -> String {
        let state: String? = switch row.turnState {
        case .working: Copy.sessionStatusWorking()
        case .waiting: Copy.sessionNeedsAttention()
        case .idle, .done: row.isWorking ? Copy.sessionWaitingBackground() : row.status == .unread ? Copy.sessionDone() : nil
        }
        let place: String? = switch content.place {
        case .branch(let name)?: name
        case let folder?: folder.folderWords()
        case nil: nil
        }
        let age: String? = row.snoozedUntil.map { Copy.sessionSnoozedBack(when: snoozeWhen($0, now: Date())) } ?? (content.age == nil ? nil : spokenAge(row.updatedAt, now: Date()))
        let work: [String?] = roomy ? [content.pullRequest?.spoken(), content.diff.map { Copy.sessionDiffSpoken(added: $0.added, removed: String($0.removed)) }] : []
        let hostName = host.map { Copy.sessionOnHost(name: $0.name) }
        return ([row.title, state, row.workspace, place, hostName] + work + [content.processesSpoken()] + content.providers + [age]).compactMap { $0 }.joined(separator: ", ")
    }
}

/// What a session's row says at the top right, in the place of its time: "Needs you" while it waits for a permission or an answer, "Done" and
/// beside it how long ago, once its turn ended and it was not opened since, how long the turn has run while it works or waits for what it started (a stopwatch that ticks
/// each second, in the colour of the ring), or else the age of its last activity. `age` is nil while the time is switched off: then none of it shows.
struct SessionTimeLabel: View {
    let row: SessionRow
    let age: String?

    var body: some View {
        // always this one view, and only its text changes: a view of its own for each state would be inserted while the row travels (a session
        // that finished), and born at the row's destination it would be ahead of the row. It ticks each second only while there is a stopwatch.
        TickingTimeline(every: row.workingSince == nil ? 60 : 1) { context in words(now: context.date) }
    }

    private func words(now: Date) -> Text {
        if let until = row.snoozedUntil, age != nil {
            // a snoozed session says when it comes back, where the age would be
            return Text(snoozeWhen(until, now: now)).foregroundStyle(.tertiary)
        } else if row.state == .waiting && age != nil {
            return Text(Copy.sessionStatusNeedsYou()).fontWeight(.medium).foregroundStyle(SessionRowView.attention)
        } else if row.status == .unread, let age {
            // the word, and beside it how long ago it ended: the time it would have shown
            let done = Text(Copy.sessionDone()).fontWeight(.medium).foregroundStyle(Color.sessionDone)
            return Text("\(done) \(Text(age).foregroundStyle(.tertiary))")
        } else if age != nil, let since = row.workingSince {
            return Text(workingElapsed(Int(now.timeIntervalSince(since)))).foregroundStyle(row.turnState == .working ? Color.thought : Color.backgroundWork)
        } else {
            return Text(age ?? "").foregroundStyle(.tertiary)
        }
    }
}

/// The providers a session has worked with, as an `AvatarGroup` of their marks (three at most, then "+n"; the pointer spreads them and brings in the rest): the provider's
/// letter where there is no mark.
struct ProviderMarks: View {
    let names: [String]
    /// The host that owns the session: its accounts are the ones the marks are drawn from (docs/adr/server/0079).
    let host: String

    var body: some View {
        AvatarGroup(names, id: \.self, max: 3, size: .xs, label: names.map { ProviderIdentityStore.shared.shortName(of: $0, host: host) }.joined(separator: ", ")) { name in
            Avatar(size: .xs) { AccountMark(account: name, host: host, size: $0) }
        }
        .foregroundStyle(.secondary)
    }
}

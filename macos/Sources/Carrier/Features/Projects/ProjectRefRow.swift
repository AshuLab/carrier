import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// One worktree or branch of a project (docs/macos/projects.md): its name and where its work stands, its verdict, its pull request, its folder in Finder and its trash.
/// While it is removed the trash's place shows a ring and then a mark, the verdict, the pull request and the folder leave, and the last line of the detail says what is happening, so nothing else moves.
struct ProjectRefRow: View {
    let ref: ProjectRef
    let model: ProjectRefsModel
    var first = false
    /// A screen of a category, where rows can be picked; the summary's main clone cannot.
    var pickable = false
    /// Why nothing here can be changed (another host's project); nil when it can.
    let readOnly: String?
    /// Whether the folder is on this Mac, so Finder can show it.
    let local: Bool
    /// The dot before the size, the colour of its part of the bar.
    var dot: Color?
    let ask: (ProjectRef) -> Void

    @Environment(\.pieceTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var job: RefJob? { model.jobs[ref.id] }
    private var busy: Bool { job?.busy == true }
    private var shown: ProjectRef { busy ? job?.ref ?? ref : ref }
    private var face: AnyTransition { .face(reduceMotion: reduceMotion) }
    /// Nil when many go at once: then no row moves on its own.
    private var faceMotion: Animation? { job?.bulk == true && model.bulk?.quiet == true ? nil : .easeOut(duration: 0.18) }

    var body: some View {
        let lines = shown.lines(now: Date())
        SettingsTabRow(
            title: shown.title(), detail: lines[0], first: first, mono: true, wrapsDetail: true,
            leading: pickable ? AnyView(box) : nil, below: AnyView(lastLine(lines[1]))
        ) {
            controls
        }
        .opacity(job?.phase == .leaving ? 0 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: job?.phase == .leaving)
    }

    private var box: some View {
        let refusal = shown.pickRefusal()
        let enabled = refusal == nil && shown.check != nil && readOnly == nil
        let on = model.picked.contains(ref.id)
        return Button { model.togglePick(ref.id) } label: { CheckMarkBox(on: on).opacity(enabled ? 1 : 0.35).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .disabled(enabled == false)
            .help(readOnly ?? refusal ?? "")
            .accessibilityLabel(Copy.projectsRefsSelect(name: shown.title()))
            .accessibilityAddTraits(on ? .isSelected : [])
            .opacity(busy ? 0 : 1)
    }

    // MARK: the last line

    /// Which face the line shows: a removal's phase, or the row's own words.
    private var lineKey: String {
        switch job?.phase {
        case nil: "idle"
        case .waiting?: "waiting"
        case .checking?: "checking"
        case .removing?: "removing"
        case .done?, .leaving?: "done"
        case .failed?: "failed"
        }
    }

    private func lastLine(_ words: String) -> some View {
        ZStack(alignment: .leading) {
            Group {
                switch job?.phase {
                case nil where shown.check == nil && words == " ":
                    Text(words).overlay(alignment: .leading) { SkeletonBar(width: 120, height: 9) }
                case nil:
                    Text(words).foregroundStyle(.secondary).help(words)
                case .failed(let failure)?:
                    ProblemLine(text: failure, size: 11)
                case .waiting?:
                    Text(Copy.projectsRefsWaiting()).foregroundStyle(.secondary)
                case .checking?:
                    Text(Copy.projectsRefsJobChecking()).foregroundStyle(.secondary).modifier(Shimmer(active: reduceMotion == false))
                case .removing(let since)?:
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        Text(removingWords(seconds: max(0, Int(context.date.timeIntervalSince(since))))).foregroundStyle(.secondary)
                    }
                    .modifier(Shimmer(active: reduceMotion == false))
                case .done?, .leaving?:
                    Text(doneWords).foregroundStyle(.secondary)
                }
            }
            // one line whatever it says, so the row keeps its height; only why something failed may take two
            .scaledFont(11.5, design: .monospaced).lineLimit(lineKey == "failed" ? 2 : 1).truncationMode(.middle)
            .id(lineKey).transition(face)
        }
        .animation(faceMotion, value: lineKey)
    }

    private var size: String { shown.path.flatMap(model.bytes).map(formatDiskSize) ?? "—" }

    private func removingWords(seconds: Int) -> String {
        guard let job else { return "" }
        switch job.ref.place {
        case .main: return Copy.projectsRefsSwitching(branch: model.defaultBranch ?? "main")
        case .origin: return Copy.projectsRefsDeletingOrigin()
        case .branch: return Copy.projectsRefsDeletingBranch()
        case .worktree:
            return job.removal.branch == true ? Copy.projectsRefsRemovingBoth(size: size, seconds: seconds) : Copy.projectsRefsRemovingFolder(size: size, seconds: seconds)
        }
    }

    private var doneWords: String {
        guard let job else { return "" }
        switch job.ref.place {
        case .main: return Copy.projectsRefsSwitched(branch: model.defaultBranch ?? "main")
        case .origin: return Copy.projectsRefsBranchDeleted()
        case .branch: return job.ref.origin != nil && job.removal.origin == nil ? Copy.projectsRefsOriginKept() : Copy.projectsRefsBranchDeleted()
        case .worktree:
            return job.removal.branch == true || job.ref.branch == nil ? Copy.projectsRefsFolderAndBranch(size: size) : Copy.projectsRefsFolderKept(size: size)
        }
    }

    // MARK: the controls

    private var controls: some View {
        HStack(spacing: Tokens.Space.s10) {
            // the verdict and the pull request keep their width, so the row's words are what gives way at the narrowest window
            // as wide checked or not, so the words beside them never wrap anew
            ZStack(alignment: .trailing) {
                if busy == false { verdict.id(shown.check == nil).transition(face) }
            }
            .frame(minWidth: 200, alignment: .trailing)
            if local, let path = shown.path {
                IconButton(icon: .folder, name: Copy.projectsReveal()) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
                    .opacity(busy ? 0 : 1)
                    .disabled(busy)
            }
            ZStack { action.id(slotKey).transition(face) }
                .frame(width: IconButton.side, height: IconButton.side)
            if shown.path != nil {
                HStack(spacing: Tokens.Space.s6) {
                    if let dot { Circle().fill(dot).frame(width: 7, height: 7).accessibilityHidden(true) }
                    Text(size).scaledFont(12).monospacedDigit().foregroundStyle(.secondary)
                }
                .frame(width: 76, alignment: .trailing)
            }
        }
        .animation(faceMotion, value: slotKey)
        .animation(faceMotion, value: shown.check == nil)
    }

    private var verdict: some View {
        HStack(spacing: Tokens.Space.s6) {
            if let check = shown.check {
                if shown.isDefault == false, shown.place != .main { StatusChip(text: check.verdict.words(), tint: tint(check.verdict)).fixedSize() }
                if let pull = check.pullRequest { PullRequestChip(number: pull.number, dot: nil, url: pull.url) }
            } else {
                SkeletonBar(width: 76, height: 14)
            }
        }
    }

    private var slotKey: String {
        switch job?.phase {
        case .waiting?: "waiting"
        case .checking?, .removing?: "ring"
        case .done?, .leaving?: "mark"
        case nil, .failed?: "trash"
        }
    }

    @ViewBuilder private var action: some View {
        switch job?.phase {
        case .waiting?:
            Circle().strokeBorder(.tertiary, lineWidth: 2).frame(width: 14, height: 14).accessibilityLabel(Copy.projectsRefsWaiting())
        case .checking?, .removing?:
            SpinningRing(diameter: 14, lineWidth: 2, color: NSColor(theme.accent)).accessibilityLabel(Copy.projectsRefsRemoving())
        case .done?, .leaving?:
            StatusMark(symbol: .check, color: .green, label: Copy.projectsRefsRemoved())
        case nil, .failed?:
            IconButton(icon: .trash, name: trashName, enabled: readOnly == nil && shown.check != nil && shown.canRemove, why: trashRefusal) { ask(shown) }
        }
    }

    private var trashName: String { shown.place == .worktree ? Copy.projectsRefsRemoveWorktreeHelp() : Copy.projectsRefsDeleteBranchHelp() }

    private var trashRefusal: String {
        if let readOnly { return readOnly }
        if shown.locked { return Copy.projectsRefsEpicRunning() }
        if shown.check == nil { return Copy.projectsRefsCheckingOne() }
        if shown.open { return Copy.projectsRefsOpenAlone() }
        return Copy.projectsRefsDefaultAlone()
    }

    private func tint(_ verdict: WorktreeVerdict) -> Color {
        switch verdict.tone {
        case .accent: theme.accent
        case .warning: .orange
        case .success: .green
        case .neutral: .secondary
        }
    }
}

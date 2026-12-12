import CarrierCore
import AppKit
import CarrierUI
import SwiftUI

/// The file explorer's panel, beside the conversation: the session's folder with its name and branch, and its tree (docs/macos/files.md).
struct FileExplorerPanel: View {
    let model: FileExplorerModel
    /// Whether the panel holds only one of the tree and the preview.
    let narrow: Bool
    /// The panel's width, which the tree shares with the preview.
    var width: CGFloat = 0
    /// How far the header's first item is from the panel's left edge: `Tokens.Space.s14`, or more when the panel is at the window's left edge (filled, sidebar hidden) and must clear
    /// the window's buttons and the sidebar's button (`HeaderMetrics.leadingInset`).
    var leadingInset: CGFloat = Tokens.Space.s14
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    /// What was just done (attached, copied), floated over the panel for a moment (`say`).
    @State var toast: Said?
    /// The tree's width while its edge is dragged.
    @State private var treeDragged: CGFloat?

    var body: some View {
        VStack(spacing: Tokens.Space.none) {
            header
            SettingsDivider()
            if model.root?.tracked == false {
                SectionNotice(icon: .info, text: Copy.explorerNotTracked(), buttons: [], compact: true)
                    .padding(.horizontal, Tokens.Space.s14).padding(.top, Tokens.Space.s10).frame(maxWidth: .infinity, alignment: .leading)
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .overlay(alignment: .bottom) {
            if let toast { Toast(toast.words).padding(.bottom, Tokens.Space.s74).transition(.opacity) }
        }
        // what is read again keeps what it showed
        .task(id: ObjectIdentifier(model)) {
            await model.load()
            // the host says when something changed and the panel reads again; leaving the panel ends it
            await model.follow()
        }
        // a host that does not answer is asked again while the panel shows it
        .task(id: hostDown) {
            while hostDown, Task.isCancelled == false {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled == false { await model.load() }
            }
        }
    }

    private var hostDown: Bool { model.problem == .hostDown || model.fileProblem == .hostDown || model.diff.problem == .hostDown }

    private var header: some View {
        HStack(spacing: Tokens.Space.s8) {
            Glyph(.folder, size: 15).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(model.root?.name ?? "").scaledFont(13, weight: .semibold).lineLimit(1).truncationMode(.middle)
                if let branch = model.root?.branch {
                    HStack(spacing: Tokens.Space.s3) {
                        Glyph(.gitBranch, size: 10).accessibilityHidden(true)
                        Text(branch).scaledFont(11).lineLimit(1).truncationMode(.middle)
                    }
                    .foregroundStyle(.secondary)
                }
            }
            .tooltip(model.root?.path ?? "")
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Tokens.Space.none)
            Menu {
                Toggle(Copy.explorerShowGenerated(), isOn: Binding(get: { model.showGenerated }, set: { on in Task { await model.setShowGenerated(on) } }))
            } label: {
                Glyph(.dots, size: 14).frame(width: IconButton.side, height: IconButton.side).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(HoverFillButtonStyle(radius: Tokens.Radius.small)).menuIndicator(.hidden).fixedSize()
            .tooltip(Copy.explorerMore())
            .accessibilityLabel(Copy.explorerMore())
            IconButton(icon: model.isFilled ? .arrowsMinimize : .arrowsMaximize, name: model.isFilled ? Copy.explorerUnfill() : Copy.explorerFill()) {
                // the conversation goes under the panel, invisible and out of reach: what had the keyboard (the message box, a terminal) must not keep it
                if model.isFilled == false { NSApp.keyWindow?.makeFirstResponder(nil) }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { model.isFilled.toggle() }
            }
            IconButton(icon: .close, name: Copy.explorerClose(), action: close)
        }
        .padding(.leading, leadingInset).padding(.trailing, Tokens.Space.s10)
        .frame(minHeight: 52)
    }

    /// The top of the tree's column: the filter by name, whose answer takes the tree's place (what is typed is asked of the host, which looks through the whole folder), and beside it the
    /// toggle that keeps only the changed files, when the folder is a repository.
    @ViewBuilder private var listControls: some View {
        if let root = model.root {
            HStack(spacing: Tokens.Space.s6) {
                GlassSearchField(text: Binding(get: { model.filter.query }, set: { model.filter.type($0) }), prompt: Copy.explorerFilterPrompt())
                if root.tracked { FileChangedToggle(model: model) }
            }
            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
        }
    }

    /// A state that takes the whole column keeps the controls above it, so the toggle that brought it can be turned off.
    private func underControls<V: View>(@ViewBuilder _ state: () -> V) -> some View {
        VStack(spacing: Tokens.Space.none) {
            listControls
            state().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    @ViewBuilder private var content: some View {
        if model.filter.isActive {
            panes { found }
        } else {
            switch model.content {
            case .loading:
                LoadingStateView(title: Copy.explorerLoadingTitle(), line: Copy.explorerLoadingLine())
            case .problem(let problem):
                FilesProblemView(problem: problem, alone: true)
            case .empty:
                EmptyStateView(icon: .folder, title: Copy.explorerEmptyTitle(), line: Copy.explorerEmptyLine())
            case .allGenerated:
                underControls {
                    SectionNotice(icon: .eyeOff, text: Copy.explorerAllGenerated(), buttons: [.init(Copy.explorerShowGenerated()) { Task { await model.setShowGenerated(true) } }], compact: true)
                        .padding(Tokens.Space.s14).frame(maxWidth: .infinity, alignment: .leading)
                }
            case .loadingChanges:
                underControls { LoadingStateView(title: Copy.explorerChangesLoadingTitle(), line: Copy.explorerChangesLoadingLine()) }
            case .noChanges:
                underControls { EmptyStateView(icon: .check, title: Copy.explorerNoChangesTitle(), line: Copy.explorerNoChangesLine()) }
            case .tree:
                panes { tree }
            }
        }
    }

    /// The list on the left, under the problem of the last read, and the preview beside it; in a narrow panel one at a time, the list while a filter is asked.
    private func panes<List: View>(@ViewBuilder _ list: () -> List) -> some View {
        let listOnly = narrow && model.filter.isActive
        return VStack(spacing: Tokens.Space.none) {
            if let problem = model.problem { FilesProblemView(problem: problem) }
            HStack(spacing: Tokens.Space.none) {
                if narrow == false || model.openFile == nil || listOnly {
                    VStack(spacing: Tokens.Space.none) {
                        listControls
                        list().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .frame(width: model.openFile == nil || listOnly ? nil : treeShown)
                }
                if let path = model.openFile, listOnly == false {
                    if narrow == false { FileTreeResizeHandle(model: model, panel: width, dragged: $treeDragged) }
                    FilePreviewView(model: model, path: path, narrow: narrow, say: say)
                }
            }
        }
    }

    /// What the host found for the filter, in its order: no match says so and offers to clear the filter.
    @ViewBuilder private var found: some View {
        switch model.filter.content {
        case .idle, .loading:
            LoadingStateView(title: Copy.explorerSearchLoadingTitle(), line: Copy.explorerSearchLoadingLine())
        case .noMatch:
            SectionNotice(
                icon: .search, text: Copy.explorerFilterNoMatch(query: model.filter.query.trimmingCharacters(in: .whitespacesAndNewlines)),
                buttons: [.init(Copy.explorerFilterClear()) { model.filter.clear() }], compact: true
            )
            .padding(Tokens.Space.s14).frame(maxWidth: .infinity, alignment: .leading)
        case .problem(let problem):
            FilesProblemView(problem: problem, search: true)
        case .results:
            FileTree(rows: model.foundRows, selected: model.selected, menu: menu(for:)) { row in
                // a narrow panel shows one thing at a time: the file takes the list's place
                Task { if narrow { await model.reveal(row.path) } else { await model.openFound(row.path) } }
            } press: { key in
                Task { await model.pressFound(key) }
            }
        }
    }

    /// The tree's width beside the preview: what the person dragged it to, or the default.
    private var treeShown: CGFloat { treeDragged ?? explorerTreeWidth(panel: width, wanted: model.treeWidth) }

    private var tree: some View {
        FileTree(rows: model.rows, selected: model.selected, menu: menu(for:)) { row in
            Task { await model.pick(row) }
        } press: { key in
            Task { await model.press(key) }
        }
    }
}

/// A problem of the panel: a folder that is gone is an empty state, and the rest a notice, orange for what the person can solve and red for what failed.
struct FilesProblemView: View {
    let problem: FilesProblem
    /// It was a file that was being read.
    var file = false
    /// It was the changes of a file.
    var diff = false
    /// It was a search by name.
    var search = false
    /// Nothing else is drawn where the problem is: it takes the place of the content, centred like an empty state, and not a notice above what is there.
    var alone = false

    var body: some View {
        if alone { centred } else { banner }
    }

    /// The problem as an empty state: red for what failed, orange for what the person can solve.
    @ViewBuilder private var centred: some View {
        switch problem {
        case .folderGone:
            banner
        case .hostDown:
            EmptyStateView(icon: .plug, title: Copy.explorerHostDownTitle(), line: Copy.explorerHostDownDetail(), tint: .orange)
        case .olderHost:
            EmptyStateView(icon: .arrowUp, title: Copy.explorerOlderTitle(), line: Copy.explorerOlderDetail(), tint: .orange)
        case .refused(let words):
            EmptyStateView(icon: .exclamation, title: Copy.explorerRefusedTitle(), line: words, tint: .orange)
        case .failed(let words):
            EmptyStateView(icon: .exclamation, title: failedTitle, line: words, tint: .red)
        case .changesFailed(let words):
            EmptyStateView(icon: .exclamation, title: Copy.explorerChangesFailedTitle(), line: words, tint: .red)
        }
    }

    private var failedTitle: String { diff ? Copy.explorerDiffFailedTitle() : file ? Copy.explorerFileFailedTitle() : search ? Copy.explorerSearchFailedTitle() : Copy.explorerFailedTitle() }

    @ViewBuilder private var banner: some View {
        switch problem {
        case .folderGone:
            EmptyStateView(icon: .folderQuestion, title: Copy.explorerGoneTitle(), line: Copy.explorerGoneLine())
        case .hostDown:
            notice(ProblemNotice(title: Copy.explorerHostDownTitle(), detail: Copy.explorerHostDownDetail(), symbol: .plug))
        case .olderHost:
            notice(ProblemNotice(title: Copy.explorerOlderTitle(), detail: Copy.explorerOlderDetail(), symbol: .arrowUp))
        case .refused(let words):
            notice(ProblemNotice(title: Copy.explorerRefusedTitle(), detail: words))
        case .failed(let words):
            notice(ProblemNotice(title: failedTitle, detail: words, failed: true))
        case .changesFailed(let words):
            notice(ProblemNotice(title: Copy.explorerChangesFailedTitle(), detail: words, failed: true))
        }
    }

    private func notice(_ notice: ProblemNotice) -> some View { notice.padding(Tokens.Space.s10) }
}

import CarrierCore
import CarrierUI
import SwiftUI

// The folder browser of the shared sheet: the folders of the server's disk, not this Mac's, in the file tree of the Files panel. It is a screen of the sheet's frame, so it brings only its
// strip and its body; the filter, the chosen path and the button that takes it are the frame's (`AddProjectScreens`). A click chooses a folder and opens or closes it; from the filter
// ↑ and ↓ move and Return takes the chosen folder, as Return in the tree does; ⌘↑ goes up; Escape clears the filter and then goes back.

/// The places to jump to, Enclosing folder and hidden folders.
struct FolderBrowserStrip: View {
    let model: FolderBrowserModel
    /// Whether the browser is the screen the person is on: one that is going out takes no key.
    let isCurrent: Bool

    var body: some View {
        ForEach(model.shortcuts) { shortcut in
            Button { Task { await model.go(to: shortcut.path) } } label: {
                Label(shortcut.title, icon: shortcut.kind == .home ? .home : .folder).labelStyle(.titleAndIcon).lineLimit(1)
            }
            .buttonStyle(CarrierButtonStyle(selected: shortcut.isCurrent))
            .help(shortcut.path)
            .accessibilityAddTraits(shortcut.isCurrent ? .isSelected : [])
        }
        Spacer(minLength: Tokens.Space.none)
        IconButton(icon: .arrowUp, name: Copy.projectsBrowseUp(), enabled: model.canGoUp, shortcut: "⌘↑") { Task { await model.up() } }
            .keyboardShortcut(isCurrent ? KeyboardShortcut(.upArrow, modifiers: .command) : nil)
        IconButton(icon: model.showHidden ? .eye : .eyeOff, name: model.showHidden ? Copy.projectsBrowseHideHidden() : Copy.projectsBrowseShowHidden(), pressed: model.showHidden) {
            model.toggleHidden()
        }
    }
}

/// The tree of folders, or what takes its place.
struct FolderBrowserFolders: View {
    let model: FolderBrowserModel
    let purpose: FolderBrowserPurpose
    /// Return in the tree.
    let choose: () -> Void

    var body: some View {
        Group {
            if model.filtering, model.rows.isEmpty {
                EmptyStateView(icon: .search, title: Copy.projectsBrowseNoMatch(), line: Copy.projectsBrowseNoMatchLine(), action: (Copy.explorerFilterClear(), { model.filter = "" }))
            } else if let line = model.emptyLine {
                EmptyLine(line)
            } else {
                FileTree(
                    rows: model.rows, selected: model.selected, label: purpose.title(), flat: model.filtering, choose: choose,
                    click: { row in Task { await model.click(row) } }, press: { key in Task { await model.press(key) } })
            }
            if let problem = model.problem {
                RetryCard(line: problem, button: Copy.projectsBrowseTryAgain()) { await model.retry() }.padding(Tokens.Space.s12)
            }
        }
        .task { await model.start() }
    }
}

import CarrierCore
import CarrierUI
import SwiftUI

/// The folder browser of the shared sheet: the folders of the server's disk, not this Mac's, in the file tree of the Files panel, on the same frame as the sheet's other screens.
/// A click chooses a folder and opens or closes it; from the filter ↑ and ↓ move and Return takes the chosen folder, as Return in the tree does; ⌘↑ goes up; Escape clears
/// the filter and then goes back.
struct FolderBrowserView<Place: View>: View {
    @Bindable var model: FolderBrowserModel
    let purpose: FolderBrowserPurpose
    /// What `~` means on the server, for the chosen path.
    let home: String
    /// The server's Carrier folder, which a folder to put a clone or a project in cannot be inside.
    let carrierFolder: String
    let choose: (String) -> Void
    let back: () -> Void
    let cancel: () -> Void
    /// Which server's disk this is, when that needs saying.
    @ViewBuilder let place: Place
    @FocusState private var filterFocused: Bool

    private var refusal: String? { model.chosen == nil ? nil : purpose.refusal(of: model.selected, carrierFolder: carrierFolder) }

    var body: some View {
        PickerFrame(
            title: purpose.title(),
            back: (Copy.projectsBack(), back),
            field: PickerField(
                text: $model.filter, prompt: purpose.placeholder(), label: Copy.projectsBrowseFilter(), focus: $filterFocused, submit: chooseIfAllowed,
                step: { press($0 < 0 ? .up : .down) }),
            escape: { if model.filter.isEmpty { back() } else { model.filter = "" } },
            cancel: (Copy.projectsCancel(), cancel),
            primary: PickerPrimary(title: purpose.primaryTitle(folder: model.chosenName), enabled: model.chosen != nil && refusal == nil, action: chooseIfAllowed)
        ) {
            place
        } strip: {
            strip
        } content: {
            folders
        } footer: {
            PickerStatus(text: refusal ?? model.chosen.map { abbreviatedSheetPath($0, home: home) } ?? "", problem: refusal != nil, mono: true)
                .accessibilityLabel(refusal ?? model.chosen.map { Copy.projectsBrowseChosen() + ": " + $0 } ?? "")
        }
        .onAppear { filterFocused = true }
        .task { await model.start() }
    }

    @ViewBuilder private var strip: some View {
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
            .keyboardShortcut(.upArrow, modifiers: .command)
        IconButton(icon: model.showHidden ? .eye : .eyeOff, name: model.showHidden ? Copy.projectsBrowseHideHidden() : Copy.projectsBrowseShowHidden(), pressed: model.showHidden) {
            model.toggleHidden()
        }
    }

    @ViewBuilder private var folders: some View {
        if model.filtering, model.rows.isEmpty {
            EmptyStateView(icon: .search, title: Copy.projectsBrowseNoMatch(), line: Copy.projectsBrowseNoMatchLine(), action: (Copy.explorerFilterClear(), { model.filter = "" }))
        } else if let line = model.emptyLine {
            EmptyLine(line)
        } else {
            FileTree(
                rows: model.rows, selected: model.selected, label: purpose.title(), flat: model.filtering, choose: chooseIfAllowed,
                click: { row in Task { await model.click(row) } }, press: { key in _ = press(key) })
        }
        if let problem = model.problem {
            RetryCard(line: problem, button: Copy.projectsBrowseTryAgain()) { await model.retry() }.padding(Tokens.Space.s12)
        }
    }

    private func press(_ key: FileTreeKey) -> KeyPress.Result {
        Task { await model.press(key) }
        return .handled
    }

    private func chooseIfAllowed() {
        if let chosen = model.chosen, refusal == nil { choose(chosen) }
    }
}

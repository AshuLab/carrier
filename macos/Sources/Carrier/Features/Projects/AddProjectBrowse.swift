import CarrierCore
import CarrierUI
import SwiftUI

// What the shared sheet does with its folder browser: the one place a folder of the server is chosen (Open a folder…, and Choose… for a clone and for a new project).

extension AddProjectSheet {
    /// Goes to the folder browser, opened at `start` (the folder being replaced) or, with none, where most of the server's projects are.
    func browse(_ purpose: FolderBrowserPurpose, from start: String? = nil) {
        problem = nil
        show(.folders(FolderBrowsing(purpose: purpose, model: model.folderBrowser(starting: start))))
    }

    func press(_ key: FileTreeKey, in browsing: FolderBrowsing) {
        Task { await browsing.model.press(key) }
    }

    /// The chosen folder, if it can be taken, goes where a folder panel's answer went: a folder to open is added or used, a folder for a clone or a new project is that one's parent.
    func choose(_ browsing: FolderBrowsing) {
        // once, and only from the browser the person is on
        guard screens.current == .folders(browsing), let path = browsing.model.chosen, browsing.refusal(carrierFolder: model.carrierFolder) == nil else { return }
        goBack()
        switch browsing.purpose {
        case .openFolder:
            addFolder(path)
        case .cloneParent(let repo):
            github.choose(parent: path, for: repo)
        case .newProjectParent:
            form.chosenParent = path
        case .locateProject:
            // Locate… is the project page's own: it never opens in this sheet
            break
        }
    }

    /// The foot of the browser: the chosen folder, or why it cannot be taken.
    func folderStatus(_ browsing: FolderBrowsing) -> some View {
        let refusal = browsing.refusal(carrierFolder: model.carrierFolder)
        let chosen = browsing.model.chosen
        return PickerStatus(text: refusal ?? chosen.map { abbreviatedSheetPath($0, home: model.home) } ?? "", problem: refusal != nil, mono: true)
            .accessibilityLabel(refusal ?? chosen.map { Copy.projectsBrowseChosen() + ": " + $0 } ?? "")
    }
}

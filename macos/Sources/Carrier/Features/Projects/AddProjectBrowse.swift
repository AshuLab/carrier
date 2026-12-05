import CarrierCore
import SwiftUI

// What the shared sheet does with its folder browser: the one place a folder of the server is chosen (Open a folder…, and Choose… for a clone and for a new project).

/// A browse in progress: what it is for, and the model that reads the server's folders for it.
struct FolderBrowsing {
    let purpose: FolderBrowserPurpose
    let model: FolderBrowserModel
}

extension AddProjectSheet {
    /// Swaps the sheet for the folder browser, opened at `start` (the folder being replaced) or, with none, at the server's home. Back returns to what was there.
    func browse(_ purpose: FolderBrowserPurpose, from start: String? = nil) {
        problem = nil
        let opening = start.flatMap { $0.isEmpty ? nil : $0 } ?? (model.home.isEmpty ? "~" : model.home)
        browsing = FolderBrowsing(purpose: purpose, model: FolderBrowserModel(host: SessionsClient(), start: opening, home: model.home, projectsPath: model.projectsPath))
    }

    func browser(_ current: FolderBrowsing) -> some View {
        FolderBrowserView(
            model: current.model, purpose: current.purpose, hostName: ServerRegistry.shared.active.displayName(), hostIsHere: model.hostIsHere, home: model.home,
            carrierFolder: model.carrierFolder, choose: finishBrowsing, back: { browsing = nil }, cancel: { dismiss() })
    }

    /// The path the person chose goes where a folder panel's answer went: a folder to open is added or used, a folder for a clone or a new project is that one's parent.
    private func finishBrowsing(_ path: String) {
        guard let purpose = browsing?.purpose else { return }
        browsing = nil
        switch purpose {
        case .openFolder:
            addFolder(path)
        case .cloneParent(let repo):
            github.choose(parent: path, for: repo)
        case .newProjectParent:
            form.chosenParent = path
        }
    }
}

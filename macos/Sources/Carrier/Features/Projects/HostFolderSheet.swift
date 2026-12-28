import CarrierCore
import CarrierUI
import SwiftUI

/// The folder browser of the shared sheet on its own, to choose a folder of a host that is not This Mac, where the system's panel shows nothing: the new place of a project and where a host's clones go.
struct HostFolderSheet: View {
    let model: ProjectsModel
    let browsing: FolderBrowsing
    let choose: (String) -> Void
    @State private var trail: PushTrail<ProjectSheetScreen>
    @FocusState private var fieldFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(model: ProjectsModel, purpose: FolderBrowserPurpose, start: String? = nil, choose: @escaping (String) -> Void) {
        let browsing = FolderBrowsing(purpose: purpose, model: model.folderBrowser(starting: start))
        (self.model, self.browsing, self.choose) = (model, browsing, choose)
        _trail = State(initialValue: PushTrail(.folders(browsing)))
    }

    /// The browser the sheet opened with: a view made again by its parent brings another, which is not the one on screen.
    private var shown: FolderBrowsing { if case .folders(let shown) = trail.current { shown } else { browsing } }

    var body: some View {
        let shown = shown
        PickerFrame(
            trail: $trail,
            title: shown.purpose.title(),
            field: PickerField(
                text: Binding(get: { shown.model.filter }, set: { shown.model.filter = $0 }), prompt: shown.purpose.placeholder(), label: Copy.projectsBrowseFilter(), focus: $fieldFocused, submit: take,
                step: { step in
                    Task { await shown.model.press(step < 0 ? .up : .down) }
                    return .handled
                }),
            escape: { if shown.model.filter.isEmpty { dismiss() } else { shown.model.filter = "" } },
            cancel: (Copy.projectsCancel(), { dismiss() }),
            primary: PickerPrimary(
                title: shown.purpose.primaryTitle(folder: shown.model.chosenName), enabled: shown.model.chosen != nil && shown.refusal(carrierFolder: model.carrierFolder) == nil, action: take)
        ) {
            Text(model.hostName).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
        } strip: { _, isCurrent in
            FolderBrowserStrip(model: shown.model, isCurrent: isCurrent)
        } content: { _, _ in
            FolderBrowserFolders(model: shown.model, purpose: shown.purpose, choose: take)
        } footer: {
            FolderBrowserStatus(browsing: shown, model: model)
        }
        .windowSheetSize(maxWidth: 800)
    }

    private func take() {
        guard let path = shown.model.chosen, shown.refusal(carrierFolder: model.carrierFolder) == nil else { return }
        dismiss()
        choose(path)
    }
}

/// The foot of the browser: the chosen folder, or why it cannot be taken.
struct FolderBrowserStatus: View {
    let browsing: FolderBrowsing
    let model: ProjectsModel

    var body: some View {
        let refusal = browsing.refusal(carrierFolder: model.carrierFolder)
        let chosen = browsing.model.chosen
        PickerStatus(text: refusal ?? chosen.map { abbreviatedSheetPath($0, home: model.home) } ?? "", problem: refusal != nil, mono: true)
            .accessibilityLabel(refusal ?? chosen.map { Copy.projectsBrowseChosen() + ": " + $0 } ?? "")
    }
}

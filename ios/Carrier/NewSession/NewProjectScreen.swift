import CarrierCore
import CarrierUI
import SwiftUI

/// New project on a server, as the Mac's sheet does it in New session (`NewProjectForm`): a name, checked against the server as it is typed, and where the folder will be. Using it
/// only fills the draft's plan: the server makes the folder and runs `git init` when the first message is sent.
struct NewProjectScreen: View {
    let projects: ProjectsModel
    let serverName: String
    let use: (String) -> Void

    @State private var name = ""
    /// What the server's listing says of the name typed.
    @State private var check = NewProjectNameCheck.idle
    @FocusState private var typing: Bool

    private var form: NewProjectForm {
        var form = NewProjectForm(defaultParent: projects.projectsPath)
        form.name = name
        return form
    }

    /// The server has said where its projects folder is, and the name can be used.
    private var ready: Bool { projects.projectsPath.isEmpty == false && form.canCreate(check: check) }

    var body: some View {
        let wrong = projects.hostProblem ?? form.problem(check: check)
        ThemedList {
            Section {
                TextField(Copy.projectsNewNameLabel(), text: $name)
                    .focused($typing)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .submitLabel(.done)
                    .onSubmit(take)
            } footer: {
                Text(wrong ?? Copy.projectsNewNameHint()).foregroundStyle(wrong == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color(Tokens.Status.attention)))
            }
            if projects.projectsPath.isEmpty == false {
                Section {
                    Text(abbreviatedSheetPath(form.folder, home: projects.home)).scaledFont(13, design: .monospaced).textSelection(.enabled)
                } header: {
                    Text(Copy.projectsNewWillCreateIn())
                } footer: {
                    Text(Copy.projectsNewDetailNewSession())
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(Tokens.Space.s12)
        .floatingFoot { PickerMainButton(title: Copy.projectsUseThisProject(), enabled: ready, action: take) }
        .navigationTitle(Copy.projectsNewTitle())
        .navigationSubtitle(serverName)
        .navigationBarTitleDisplayMode(.inline)
        .task { if projects.projectsPath.isEmpty { await projects.refresh() } }
        .task(id: form.folder) { await projects.checkTypedProjectName(name, into: form.parent) { check = $0 } }
        .onAppear { typing = true }
    }

    private func take() {
        if ready { use(name) }
    }
}

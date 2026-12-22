import CarrierCore
import CarrierUI
import SwiftUI

// The New project… screen of the shared sheet: a name and where the folder is made.

extension AddProjectSheet {
    /// Swaps the sheet for the form of New project…, with `name` already typed.
    func startNewProject(_ name: String) {
        form = NewProjectForm(defaultParent: defaultParent)
        form.name = name
        nameCheck = .idle
        problem = nil
        creating = true
    }

    /// The form of New project…: a name (a plain folder name) in the field at the head, where it is made (`<projects folder>/local/<name>`, with Choose… for this one only) in the strip,
    /// and the name's rule or what is wrong with it at the foot. Create asks the host to make the folder and register it, then closes the sheet and opens the project's page; a name
    /// whose folder is there is refused with the reason and nothing is written.
    var newProjectForm: some View {
        let reason = form.problem(check: nameCheck)
        let wrong = problem ?? reason
        return PickerFrame(
            title: Copy.projectsNewTitle(),
            back: (Copy.projectsBack(), leaveForm),
            field: PickerField(
                text: $form.name, prompt: Copy.projectsNewFieldPlaceholder(), label: Copy.projectsNewNameLabel(), icon: .folderPlus, invalid: reason != nil,
                focus: $nameFocused, submit: createProject),
            escape: leaveForm,
            cancel: (Copy.projectsCancel(), { dismiss() }),
            primary: PickerPrimary(
                title: mode.actsAtOnce ? Copy.projectsCreate() : Copy.projectsUseThisProject(), enabled: form.canCreate(check: nameCheck) && making == false, action: createProject)
        ) {
            place
        } strip: {
            destination
        } content: {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                PickerSectionLabel(Copy.projectsNewWhatHappens())
                Text(mode.actsAtOnce ? Copy.projectsNewDetailSettings() : Copy.projectsNewDetailNewSession())
                    .scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Tokens.Space.s10)
            }
            .padding(.horizontal, Tokens.Space.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
        } footer: {
            PickerStatus(text: wrong ?? Copy.projectsNewNameHint(), problem: wrong != nil, announces: true)
        }
        .onAppear { nameFocused = true }
        .onChange(of: form.name) { problem = nil }
        // the host's listing of the folder says whether the name is taken, once typing pauses and again when the folder changes
        .task(id: form.folder) { await checkName() }
    }

    /// Where the folder will be made, in the strip.
    private var destination: some View {
        HStack(spacing: Tokens.Space.s8) {
            Text(Copy.projectsNewWillCreateIn()).scaledFont(12).foregroundStyle(.secondary).fixedSize()
            Text(abbreviatedSheetPath(form.folder, home: model.home))
                .scaledFont(11, design: .monospaced)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(form.folder)
            Spacer(minLength: Tokens.Space.none)
            if mode.actsAtOnce {
                Button(Copy.projectsChooseEllipsis()) { browse(.newProjectParent, from: form.parent) }
                    .buttonStyle(CarrierButtonStyle(size: .regular))
                    .accessibilityLabel(Copy.projectsNewChooseWhere())
            }
        }
        .padding(.horizontal, Tokens.Space.s10)
    }

    private func leaveForm() {
        problem = nil
        creating = false
    }

    /// Asks the host whether `<parent>/local/<name>` is taken: the name is `checking` at once, and the answer of a name that was typed over since is dropped.
    private func checkName() async {
        let name = form.name
        guard name.isEmpty == false, projectNameProblem(name) == nil else {
            nameCheck = .idle
            return
        }
        nameCheck = .checking
        try? await Task.sleep(for: .milliseconds(300))
        guard Task.isCancelled == false else { return }
        let found = await model.checkNewProjectName(name, into: form.parent)
        if Task.isCancelled == false { nameCheck = found }
    }

    private func createProject() {
        guard form.canCreate(check: nameCheck), making == false else { return }
        if let newSession {
            newSession.choose(newProject: form.name)
            dismiss()
            return
        }
        making = true
        problem = nil
        let name = form.name
        let parent = form.chosenParent
        Task {
            defer { making = false }
            do {
                let folder = try await model.createProject(name, into: parent)
                dismiss()
                openProject(folder)
            } catch ControlError.remote(let refusal) {
                problem = refusal.shown()
            } catch {
                problem = hostNotRunningWords()
            }
        }
    }
}

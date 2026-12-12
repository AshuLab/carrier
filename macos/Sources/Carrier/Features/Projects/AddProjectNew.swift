import CarrierCore
import CarrierUI
import SwiftUI

// The New project… form of the shared sheet: a name and where the folder is made.

extension AddProjectSheet {
    /// The form of New project…: a name (a plain folder name) and where it is made, `<projects folder>/local/<name>` with Choose… for this one only. Create asks the
    /// host to make the folder and register it, then closes the sheet and opens the project's page; a name whose folder is there is refused with the reason and nothing is written.
    var newProjectForm: some View {
        let reason = form.problem(check: nameCheck)
        return VStack(spacing: Tokens.Space.none) {
            VStack(alignment: .leading, spacing: Tokens.Space.s14) {
                HStack(spacing: Tokens.Space.s12) {
                    Glyph(.folderPlus, size: 16).foregroundStyle(.tint)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(.tint.opacity(0.16)))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        Text(Copy.projectsNewTitle()).scaledFont(16, weight: .semibold)
                        Text(mode.actsAtOnce ? Copy.projectsNewDetailSettings() : Copy.projectsNewDetailNewSession()).scaledFont(12).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    Text(Copy.projectsNewOn()).sectionLabel()
                    hostLine
                }
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    Text(Copy.projectsName()).sectionLabel()
                    TextField("", text: $form.name, prompt: Text(Copy.projectsNewNamePrompt()))
                        .settingsField(icon: .folder, focused: $nameFocused)
                        .autocorrectionDisabled()
                        .writingToolsBehavior(.disabled)
                        .accessibilityLabel(Copy.projectsNewNameLabel())
                        .onSubmit(createProject)
                        .onChange(of: form.name) { problem = nil }
                    Text(Copy.projectsNewNameHint()).scaledFont(11).foregroundStyle(.tertiary)
                }
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    Text(mode.actsAtOnce ? Copy.projectsNewCreateIn() : Copy.projectsNewWillCreateIn()).sectionLabel()
                    HStack(spacing: Tokens.Space.s8) {
                        Text(abbreviatedSheetPath(form.folder, home: model.home))
                            .scaledFont(11, design: .monospaced)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(form.folder)
                        if mode.actsAtOnce {
                            Button(Copy.projectsChooseEllipsis()) { browse(.newProjectParent, from: form.parent) }
                                .buttonStyle(SecondaryCapsuleButtonStyle())
                                .accessibilityLabel(Copy.projectsNewChooseWhere())
                        }
                        Spacer(minLength: 0)
                    }
                }
                if let line = problem ?? reason { ProblemLine(text: line) }
            }
            .padding(.horizontal, Tokens.Space.s24)
            .padding(.top, Tokens.Space.s22)
            .padding(.bottom, Tokens.Space.s16)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)
            SettingsDivider()
            HStack(spacing: Tokens.Space.s12) {
                Button(Copy.projectsBack()) {
                    problem = nil
                    creating = false
                }
                .buttonStyle(SecondaryCapsuleButtonStyle())
                Spacer(minLength: 8)
                Button(Copy.projectsCancel()) { dismiss() }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(mode.actsAtOnce ? Copy.projectsCreate() : Copy.projectsUseThisProject(), action: createProject)
                    .buttonStyle(PrimaryCapsuleButtonStyle())
                    .disabled(form.canCreate(check: nameCheck) == false || making)
            }
            .padding(.horizontal, Tokens.Space.s20)
            .padding(.vertical, Tokens.Space.s12)
        }
        .onAppear { nameFocused = true }
        // the host's listing of the folder says whether the name is taken, once typing pauses and again when the folder changes
        .task(id: form.folder) { await checkName() }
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

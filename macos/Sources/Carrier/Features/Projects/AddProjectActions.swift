import AppKit
import CarrierCore
import SwiftUI
import UniformTypeIdentifiers

// What choosing does in the shared sheet: a row, a pasted address, a clone and a folder dropped from Finder.

extension AddProjectSheet {
    func activate(_ item: ProjectSheetResult) {
        guard item.isEnabled else { return }
        if item.host != nil {
            openOnOtherHost(item)
            return
        }
        if item.isMissing {
            locate(item)
            return
        }
        if let newSession {
            dismiss()
            Task { await newSession.choose(item) }
            return
        }
        switch item.kind {
        case .addPath(let path):
            addFolder(path)
        case .existingProject(let project):
            dismiss()
            openProject(project.path)
        case .cloneRepo(let repo, let parent):
            clone(repo, into: parent)
        case .scratch:
            // only New session lists it
            break
        }
    }

    /// Lists every repository, and moves the highlight from "Show all" to the first one that was not listed.
    func showAllRepositories() {
        let shown = Set(state.items.map(\.id))
        allRepositories = true
        let all = state
        guard let id = all.items.first(where: { shown.contains($0.id) == false })?.id ?? all.defaultResult?.id else { return }
        highlight.choose(id)
        announce(all.spoken(id))
    }

    /// Points the project whose folder is gone at the folder the person chooses, as its page's Locate… does; the row follows the file.
    private func locate(_ item: ProjectSheetResult) {
        guard let folder = chooseLocatedFolder(of: item.title) else { return }
        problem = nil
        Task { if await model.locate(path: item.path, to: folder) == false { problem = model.failure } }
    }

    func addFolder(_ path: String) {
        problem = nil
        if let newSession {
            dismiss()
            Task { await newSession.choose(folder: path) }
            return
        }
        Task {
            switch await model.add(folder: path) {
            case .added(let addedPath), .existing(let addedPath):
                dismiss()
                openProject(addedPath)
            case nil:
                problem = model.failure ?? model.problems.first?.text() ?? Copy.projectsDropCannotAdd()
            }
        }
    }

    // MARK: GitHub

    /// The person's repositories, kept by the host's model so the next open shows them at once; its words when they cannot be listed are the model's too.
    func readRepositories() async {
        await model.refreshRepositories()
        repositoriesAsked = true
    }

    /// A pasted address that is not in the person's repositories is looked up on GitHub once typing pauses, so a repository the login cannot see says so
    /// before Clone is pressed.
    func checkPastedRepository() {
        checkTask?.cancel()
        guard let repo = repoReference(query),
            model.repositories.contains(where: { $0.name.lowercased() == repo.lowercased() }) == false
        else { return }
        let key = repo.lowercased()
        switch github.visibility[key] {
        case .visible, .notVisible, .problem: return
        case .checking, nil: break
        }
        github.visibility[key] = .checking
        checkTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard Task.isCancelled == false else { return }
            do {
                guard let client else { return }
                let seen = try await client.repoBranches(repo)
                github.visibility[key] = .visible
                if let isPrivate = seen.isPrivate { github.found[key] = AvailableRepo(name: repo, isPrivate: isPrivate, about: seen.about) }
            } catch ControlError.remote(let refusal) {
                github.visibility[key] = isRepoNotVisible(refusal) ? .notVisible : .problem(refusal.shown())
            } catch {
                github.visibility[key] = nil
            }
        }
    }

    private func clone(_ repo: String, into parent: String?) {
        problem = nil
        Task {
            do {
                try await model.startClone(repo, into: parent)
                dismiss()
            } catch ControlError.remote(let refusal) {
                problem = refusal.shown()
            } catch {
                problem = hostNotRunningWords()
            }
        }
    }

    // MARK: Drop

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard fileProviders.isEmpty == false else { return false }
        let total = fileProviders.count
        var loaded: [Int: URL] = [:]
        var remaining = total
        let lock = NSLock()
        for (index, provider) in fileProviders.enumerated() {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                let collected: [URL]? = lock.withLock {
                    if let url { loaded[index] = url }
                    remaining -= 1
                    guard remaining == 0 else { return nil }
                    return (0..<total).compactMap { loaded[$0] }
                }
                guard let urls = collected else { return }
                Task { @MainActor in
                    applyDrop(urls.map(\.path))
                }
            }
        }
        return true
    }

    private func applyDrop(_ paths: [String]) {
        problem = nil
        if newSession != nil, let first = paths.first {
            addFolder(first)
            return
        }
        Task {
            let outcome = await applyDroppedProjectPaths(paths, home: model.home) { path in
                let result = await model.add(folder: path)
                return (result, model.failure ?? model.problems.first?.text())
            }
            switch outcome {
            case .open(let path):
                dismiss()
                openProject(path)
            case .addedMultiple:
                dismiss()
            case .refused(let message):
                problem = message
            }
        }
    }
}

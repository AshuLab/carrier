import Foundation

// The clones the host runs and the projects it makes from scratch: what the add sheet asks of the model besides a folder.

extension ProjectsModel {
    /// The rows of the clones that are running or failed, to show among the projects: they are not projects yet.
    public var cloneRows: [ProjectRow] { clones.map(ProjectRow.init(clone:)) }

    /// Asks the host which clones run or failed. A host that is not running, or is older, leaves what was known: the clones are the host's, and what
    /// it cannot say is not a reason to forget them. The projects are read after, so a clone that just finished is a project when it stops being a clone.
    public func refreshClones() async {
        guard let latest = try? await host.listProjectClones() else { return }
        let wasBusy = isBusy
        if clones != latest { clones = latest }
        if wasBusy == false, isBusy { wakeFollowers() }
        await refresh()
    }

    /// Starts cloning `repo` into `parent` (nil: the projects folder) and puts the clone in the list at once; throws the host's words when it refuses.
    /// A repository that is a project already (`alreadyProject`) is not a clone: nothing is listed, and `folder` of the answer is that project's.
    @discardableResult public func startClone(_ repo: String, into parent: String?) async throws -> ProjectClone {
        let started = try await host.cloneProject(repo, into: parent)
        if started.state == .alreadyProject {
            await refresh()
            return started
        }
        let wasBusy = isBusy
        clones = clones.filter { $0.id != started.id } + [started]
        if wasBusy == false, isBusy { wakeFollowers() }
        return started
    }

    /// Asks the host to make `<parent>/local/<name>` with `git init` and register it (origin `created`), then reads the projects so the project is in `rows`; answers its
    /// folder, or throws the host's words when it refuses (a folder that is already there, a name it does not take, a host that is older).
    public func createProject(_ name: String, into parent: String?) async throws -> String {
        let folder = try await host.newProject(name, into: parent)
        await refresh()
        return folder
    }

    /// Whether `<parent>/local/<name>` is a project of the list or a folder that is already there, from the host's listing of `<parent>/local` (names compared without regard to case):
    /// a new project cannot be made at it. A folder the host does not have yet is free; a listing it cannot give (an older host, not answering, a path it refuses) is `unknown`, and
    /// the host refuses a name that is taken when the project is made.
    public func checkNewProjectName(_ name: String, into parent: String) async -> NewProjectNameCheck {
        if rows.contains(where: { isSameSheetFolder($0.path, parent + "/local/" + name, home: home) }) { return .taken }
        do {
            let listing = try await host.listDirectory(parent + "/local")
            if nameIsTaken(name, in: listing) { return .taken }
            return listing.truncated ? .unknown : .free
        } catch ControlError.remote(let refusal) where refusal.has("folder.missing") {
            return .free
        } catch {
            return .unknown
        }
    }

    /// The check of a name as the New project form has it typed, again each time the name or the folder changes (the caller cancels the one before): `say` gets `idle` for a name that
    /// cannot be used, else `checking` at once and, after `pause` with no other ask, what the server's listing says (`checkNewProjectName`).
    public func checkTypedProjectName(_ name: String, into parent: String, pause: Duration = .milliseconds(300), say: @MainActor (NewProjectNameCheck) -> Void) async {
        guard name.isEmpty == false, projectNameProblem(name) == nil else { return say(.idle) }
        say(.checking)
        try? await Task.sleep(for: pause)
        guard Task.isCancelled == false else { return }
        let found = await checkNewProjectName(name, into: parent)
        if Task.isCancelled == false { say(found) }
    }

    /// Forgets a failed clone: the host drops it and the row goes.
    public func dismissClone(_ repo: String) async {
        if let left = try? await host.dismissClone(repo) { clones = left }
    }
}

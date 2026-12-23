import Foundation

// What the New session picker offers besides the list it reads: the rows that join a project's servers, which server a folder is opened or a project made on, and what those two pick.

extension NewSessionPicker {
    /// The rows of the list: every server's projects, or the ones of the server it is narrowed to (`pickerGroups`). A search keeps a row when it matches its folder on any server,
    /// and the row still says every server that has it.
    public var groups: [ProjectGroup] {
        let hosts = hosts
        let all = pickerGroups(sections(of: hosts, query: ""), server: narrowed)
        guard query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false else { return all }
        let found = Set(sections(of: hosts, query: query).flatMap(\.projects).map(\.id))
        return all.filter { $0.places.contains { found.contains($0.id) } }
    }

    /// Every server that answers and has this project, with the folder it is in there, the latest used first; the project alone when no other has it. It asks every server of the app,
    /// not only the ones this picker offers, so a chat can move from one to another (`NewChat.choose(.project(place))`).
    public func places(of project: PickerProject) -> [PickerProject] {
        pickerGroups(sections(of: root.hosts, query: "")).first { $0.places.contains { $0.id == project.id } }?.places ?? [project]
    }

    private func sections(of hosts: [PickerHost], query: String) -> [PickerSection] { pickerSections(hosts, query: query, bundle: bundle, locale: locale) }

    /// The servers of the app that answer and have Scratch sessions, where a Scratch draft can move to.
    public var scratchHosts: [PickerHost] { root.hosts.filter { $0.answers && connections.connection(for: $0.id)?.offers?.scratch == true } }

    /// The servers Open folder and New project can act on: the one the list is narrowed to, else each that answers. With more than one, the person is asked.
    public var folderHosts: [PickerHost] { hosts.filter { (narrowed == nil || $0.id == narrowed) && $0.answers } }

    /// A folder of a server as a project: its entry when the server lists it (also one hidden from New session), else a stand-in named as the folder, which gives the screens a name and a tile.
    func project(at path: String, on host: String) -> PickerProject? {
        guard let connection = connections.connection(for: host) else { return nil }
        let model = model(for: connection)
        // the rows as the list has them, with when each was last worked in
        let rows = hosts.first { $0.id == host }?.rows ?? model.rows
        let row = rows.first { isSameSheetFolder($0.path, path, home: model.home) } ?? ProjectRow(path: path, name: projectFolderName(path), repo: nil)
        return PickerProject(host: host, hostName: connection.name, hostIcon: connection.icon, row: row, home: model.home)
    }

    /// What choosing the folder `path` of `host` in the folder browser picks; nil for a server that is gone.
    public func folderChoice(_ path: String, on host: String) -> NewChatChoice? { project(at: path, on: host).map(NewChatChoice.project) }

    /// The draft of a session in a new project called `name` on `host`: only its plan, the server makes the folder when the first message is sent. Nil until the server has said
    /// where its projects folder is.
    public func draft(newProject name: String, on host: String) -> NewSessionModel? {
        guard let projects = projectsModel(for: host), projects.projectsPath.isEmpty == false, let draft = draft(on: host) else { return nil }
        draft.plan(newProject: name, projects: projects)
        return draft
    }

    /// Moves a draft to a new project on `host`, as `move(_:to:)` moves it to a project. False when a file it holds cannot leave its server, or that server has not said where its projects folder is.
    @discardableResult public func move(_ draft: NewSessionModel, toNewProject name: String, on host: String) -> Bool {
        guard let projects = projectsModel(for: host), projects.projectsPath.isEmpty == false else { return false }
        guard draft.canMove(to: host) else {
            draft.refuseMove()
            return false
        }
        draft.refusal = nil
        draft.clearWorkspace()
        if draft.hostId != host { draft.choose(host: host) }
        draft.plan(newProject: name, projects: projects)
        // the screen reads the server again for the new workspace, and what was still being read for the old one is dropped
        draft.starts += 1
        return true
    }
}

extension NewSessionModel {
    /// A new project chosen before the draft has read its server: the projects folder is the one that server's list already said.
    fileprivate func plan(newProject name: String, projects: ProjectsModel) {
        projectsPath = projects.projectsPath
        home = projects.home
        choose(newProject: name)
    }
}

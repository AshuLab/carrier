import CarrierCore
import SwiftUI

/// What the screens inside a tab ask of the app's shell (the tabs): they cannot reach it, so they call these.
struct ShellActions {
    /// Opens that server's page, or the hosts with no id: the side menu, or Remote Hosts on a wide screen.
    var openServers: (String?) -> Void = { _ in }
    /// Opens Fleet with that host's epics.
    var openFleet: (String) -> Void = { _ in }
    /// Opens the sheet that picks where a new session runs, with one server's projects alone when its id is given.
    var newSession: (String?) -> Void = { _ in }
    /// Opens that sheet on a server's folders or on its new project, for a server with no projects yet.
    var addProject: (PickerRoute.Start) -> Void = { _ in }
    /// Pushes a new session's chat on this tab's stack, for a way in that names where already.
    var startSession: (NewChatStart) -> Void = { _ in }
    /// A new session of its own, for a chat that becomes one in place (a cancelled preparation).
    var newChat: (NewChatStart) -> NewChat? = { _ in nil }
    /// A saved draft is discarded: nothing goes on saving it.
    var forgetDraft: (NewSessionDraftRow) -> Void = { _ in }
    /// The same for what was written in a session.
    var forgetSessionDraft: (SessionKey) -> Void = { _ in }
    /// Opens a call with that server over everything, or fixture mode's with none.
    var call: (ServerRecord?) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var shell = ShellActions()
}

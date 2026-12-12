import CarrierCore
import Foundation

extension EngineConfigSender {
    /// The app's, for This Mac's server and no other (docs/adr/server/0080): its sessions service's socket, and `carrier config` through the setup the app starts Carrier with when it does not answer.
    /// Whichever host the app is looking at, a change of Roles, Watching, Behavior or the Engine page's identity goes here.
    @MainActor static var app: EngineConfigSender { HostConnections.shared.thisMacConfigSender(launcher: .app) }

    /// A change that is still waiting when the app quits, sent in place (the app is gone before a task would end): to the host that answers, and through `carrier config` only when no host answers.
    func sendBeforeQuit(_ change: EngineConfigChange) {
        guard let command = commandBeforeQuit(change) else { return }
        _ = try? shortRun(command.program, command.arguments, environment: command.environment, input: command.input, limit: command.limit)
    }
}

/// The role edits of the Roles page, a repo's role screens and the Engine page, one at a time and in the order they were made.
@MainActor private let roleEdits = EngineConfigQueue()

/// Sends a change of `engine.json` the pages make a field at a time and shows what the engine answered like a reload (`ReloadNote`): `.saved`, or why it was refused.
@MainActor func saveToEngine(_ change: EngineConfigChange) async -> RoleSave {
    await roleEdits.save(change, send: EngineConfigSender.app.send)
}

/// Like `saveToEngine`, for a change that sends a whole value again: it is built when its turn in the queue comes, from the file as the saves before it left it. nil when `build` has nothing to send.
@MainActor func saveToEngine(building build: @escaping @MainActor () -> EngineConfigChange?) async -> RoleSave? {
    await roleEdits.save(building: build, send: EngineConfigSender.app.send)
}

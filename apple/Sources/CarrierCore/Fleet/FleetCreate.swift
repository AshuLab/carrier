import Foundation

// What the setup's Finish came to: the host's answer to `createEngineConfig` told apart by what the wizard does about it.

public enum FleetCreateOutcome: Equatable, Sendable {
    /// The file is made; `engine` says whether a running engine took it (it is `notRunning` for a file that is new).
    case created(EngineConfigReply.Engine)
    /// The file is there already (someone made it while the wizard was open): the wizard gives way to the page.
    case alreadySetUp
    /// The host refused a choice, naming the key path (`repos[0]`, `agents.author.provider`) and the kind of problem (`notAProject`, `invalid`); nothing was written.
    case refused(path: String, problem: String, Refusal)
    /// A host older than the app, which does not know the request: it has to be restarted, in the words of `sessionsHostRestartNotice`.
    case hostOlder
    /// Any other refusal (the host is not answering, it took too long), in words.
    case failed(Refusal)
}

/// Asks This Mac's server to make `engine.json` and tells apart how that went; an error nobody expects goes to the log.
public func createFleetConfig(_ request: CreateEngineConfig, on host: SessionsHost) async -> FleetCreateOutcome {
    do {
        return .created(try await host.createEngineConfig(request).engine)
    } catch ControlError.remote(let refusal) {
        return fleetCreateOutcome(refusal)
    } catch {
        // a host that is not there or does not answer in time is expected; anything else is not
        if case ControlError.closed = error {} else if case ControlError.timeout = error {} else {
            FileHandle.standardError.write(Data("carrier: creating engine.json failed: \(error)\n".utf8))
        }
        return .failed(ConversationModel.refusal(error))
    }
}

/// The outcome a refusal of `createEngineConfig` stands for.
func fleetCreateOutcome(_ refusal: Refusal) -> FleetCreateOutcome {
    if refusal.has("request.invalid") { return .hostOlder }
    guard refusal.has("config.problem"), let path = refusal.params["path"]?.text, let problem = refusal.params["problem"]?.text else { return .failed(refusal) }
    if path == "(file)", problem == "alreadySetUp" { return .alreadySetUp }
    return .refused(path: path, problem: problem, refusal)
}

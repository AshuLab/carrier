import CarrierCore
import Foundation
import Observation
import SwiftUI

/// What the Server page and the first row of the sidebar read about the server of this Mac (docs/macos/settings-server.md): whether its sessions service answers,
/// the version it reports and how many sessions it has. Read off its socket and never off the server the app shows sessions from, so it says the same while a
/// server of another Mac is in use. The page asks again every few seconds while it is open; the sidebar's row asks when the window opens and when the app
/// comes back to the front, and after Start and Stop.
@MainActor @Observable final class ServerStatusModel {
    static let shared = ServerStatusModel()

    struct Counts: Equatable { let working: Int; let total: Int }

    /// Nil before the socket has said anything.
    private(set) var facts: HostFacts?
    private(set) var counts: Counts?
    /// What the app is doing to the server: starting it (the alert is the starter's) or stopping it.
    private(set) var starting = false
    private(set) var stopping = false
    /// Why the last Stop did not work, in words; cleared by the next Start or Stop.
    private(set) var failure: String?

    var status: ServerStatus { serverStatus(facts: facts, starting: starting, stopping: stopping) }
    var version: String? { facts?.hostVersion }
    var startedAt: Date? { facts?.hostStartedAt }

    /// Asks the socket (off the main thread) and, when it answers, the sessions it holds.
    func refresh() async {
        let read = await Task.detached { await HostProbe.app.read(nil) }.value
        facts = read
        guard read.hostRunning else { counts = nil; return }
        let list = try? await SessionsClient(socketPath: { sessionsSocketPath() }).list(archived: false)
        counts = list.map { Counts(working: $0.filter { $0.state != .idle }.count, total: $0.count) }
    }

    /// Starts the server of this Mac and looks again when it is up (or the starter has said why it is not).
    func start() {
        guard starting == false, stopping == false else { return }
        starting = true
        failure = nil
        SessionsHostStarter.shared.startThisMac { [self] _ in
            Task { @MainActor in
                starting = false
                await refresh()
            }
        }
    }

    /// Asks the server to stop and waits for its socket to go (15 s at most, as the restart of the engine does), then looks again.
    func stop() {
        guard starting == false, stopping == false else { return }
        stopping = true
        failure = nil
        let socket = sessionsSocketPath()
        Task {
            do {
                try await Task.detached { try send(.stop, socketPath: socket) }.value
                let deadline = Date().addingTimeInterval(15)
                while Date() < deadline {
                    let answers = await Task.detached { ControlClient.connect(path: socket) != nil }.value
                    if answers == false { break }
                    try await Task.sleep(for: .milliseconds(250))
                }
            } catch {
                FileHandle.standardError.write(Data("carrier: the sessions service was not stopped: \(error)\n".utf8))
                failure = Copy.serverStopFailed()
            }
            stopping = false
            await refresh()
        }
    }
}

extension ServerTone {
    /// The colour of the state's dot; the word beside it says the state too.
    var color: Color {
        switch self {
        case .good: .green
        case .pending, .attention: .orange
        case .bad: .red
        }
    }
}

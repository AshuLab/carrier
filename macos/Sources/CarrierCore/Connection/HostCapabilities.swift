import Foundation
import Observation

/// What Settings may offer, read from the chat host's hello and not from the engine's (ADR 0067): the host answers the writes of `engine.json` whether the engine is stopped or running, so the
/// choice of a screen does not wait for an engine. Read again when the host's list arrives and when Settings opens; a host that does not answer offers nothing.
@MainActor @Observable public final class HostCapabilities {
    /// The host's hello lists `extraReviewers`: Roles offers Add a reviewer and edits and removes them, and Watching saves a repo's own list.
    public private(set) var canEditExtraReviewers = false

    @ObservationIgnored private let host: ChatHost

    public init(host: ChatHost) { self.host = host }

    public func refresh() async {
        let listed = try? await host.capabilities()
        canEditExtraReviewers = listed?.contains(.extraReviewers) == true
    }
}

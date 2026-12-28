@testable import CarrierCore

// The fake hosts of these tests are about other requests: none of them has a folder to explore. The explorer's own tests read a `SessionsClient` of the fixture host.
extension SessionsHost {
    func sessionRoot(_ id: String) async throws -> SessionRoot { throw ControlError.closed }
    func sessionFolder(_ id: String, path: String, generated: Bool) async throws -> SessionFolder { throw ControlError.closed }
    func sessionChanges(_ id: String) async throws -> SessionChanges { throw ControlError.closed }
    func sessionFile(_ id: String, path: String, secret: Bool) async throws -> SessionFile { throw ControlError.closed }
    func sessionPage(_ id: String, page: String) async throws -> String { throw ControlError.closed }
    func sessionDiff(_ id: String, path: String, secret: Bool) async throws -> SessionFileDiff { throw ControlError.closed }
    func sessionLinks(_ id: String, names: [String]) async throws -> [SessionLink] { throw ControlError.closed }
    func sessionSearch(_ id: String, query: String) async throws -> SessionSearchReply { throw ControlError.closed }
}

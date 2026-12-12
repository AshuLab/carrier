import Foundation

// What the file explorer asks of its host: the folder, a folder's entries, what changed and a file (docs/specs/file-explorer.md).

extension SessionsClient {
    /// The host runs git in the folder, so the wait for these two is longer than the 5 seconds of the other requests.
    public func sessionRoot(_ id: String) async throws -> SessionRoot {
        try await link.read("sessionRoot", fields: ",\"sessionId\":\(jsonString(id))", timeout: 10)
    }

    public func sessionFolder(_ id: String, path: String, generated: Bool) async throws -> SessionFolder {
        // the host's own limit (src/sessions/server.ts): at most 4096 characters
        if path.utf16.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"sessionId\":\(jsonString(id)),\"path\":\(jsonString(path))" + (generated ? ",\"generated\":true" : "")
        return try await link.read("sessionFolder", fields: fields, timeout: 10)
    }

    /// git reads every file that moved since it last looked, which in a big repository takes a while.
    public func sessionChanges(_ id: String) async throws -> SessionChanges {
        try await link.read("sessionChanges", fields: ",\"sessionId\":\(jsonString(id))", timeout: 30)
    }

    public func sessionFile(_ id: String, path: String, secret: Bool) async throws -> SessionFile {
        // the host's own limit, as `sessionFolder`'s
        if path.utf16.count > 4096 { throw ControlError.remote(.folderUnusable) }
        let fields = ",\"sessionId\":\(jsonString(id)),\"path\":\(jsonString(path))" + (secret ? ",\"secret\":true" : "")
        return try await link.read("sessionFile", fields: fields, timeout: 10)
    }
}

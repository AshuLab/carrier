import Foundation

// A file goes to the host in chunks (docs/specs/sessions-service.md, "Attachments"): `beginAttachment` says its name and size and gets an id, `putAttachmentChunk` sends the bytes in order,
// `finishAttachment` gets the path the host keeps the file at, and `discardAttachment` takes a file away again. A chunk is far under the 64 KiB frame of the remote connection. They go over the
// connection `SessionsLink` keeps, so a file needs no new connection (which a remote host may refuse for a while), and the reads of the app go between two chunks.
// The host holds an upload with the connection that began it: a connection that goes takes what is not whole.

/// The bytes of a chunk: its base64 and the rest of the request stay under 64 KiB, which is what a frame of the remote connection holds.
public let attachmentChunkBytes = 32 * 1024

/// The parts a file of `size` bytes goes in, in order: each `attachmentChunkBytes` long, the last what is left. An empty file has none.
public func attachmentChunks(ofSize size: Int64) -> [Range<Int64>] {
    stride(from: Int64(0), to: size, by: attachmentChunkBytes).map { $0..<min($0 + Int64(attachmentChunkBytes), size) }
}

/// What the host says of a file it keeps for a message: its id (to take it away) and the path the message names.
public struct HostAttachment: Equatable, Sendable {
    public let id: String
    public let path: String

    public init(id: String, path: String) { (self.id, self.path) = (id, path) }
}

/// The four requests of an upload, as the app writes them: the command and the rest of the request object.
enum AttachmentRequest: Equatable {
    case begin(name: String, size: Int64)
    case put(id: String, offset: Int64, data: String)
    case finish(id: String)
    case discard(id: String)

    var command: String {
        switch self {
        case .begin: "beginAttachment"
        case .put: "putAttachmentChunk"
        case .finish: "finishAttachment"
        case .discard: "discardAttachment"
        }
    }

    /// Throws for an id that is not a UUID: the host takes no other, and none goes on the wire that it did not make.
    var fields: String {
        get throws {
            switch self {
            case .begin(let name, let size): ",\"name\":\(jsonString(name)),\"size\":\(size)"
            case .put(let id, let offset, let data): ",\"attachment\":\"\(try wireId(id))\",\"offset\":\(offset),\"data\":\"\(data)\""
            case .finish(let id), .discard(let id): ",\"attachment\":\"\(try wireId(id))\""
            }
        }
    }
}

struct BegunAttachment: Decodable { let attachment: String }
struct ReceivedChunk: Decodable { let received: Int64 }
struct FinishedAttachment: Decodable { let path: String }

extension SessionsClient {
    /// Sends `file` to the host and answers where it keeps it. `progress` is told the bytes the host has, after each chunk. The file is read as it is when its upload begins: one that is shorter by the end (it changed meanwhile) fails.
    public func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment {
        try await link.upload(file, progress: progress)
    }

    /// Takes an uploaded file away from the host, whole or not; a file that is not there is no error. On a connection of its own: the host may be one that was let go, whose kept connection must not open again.
    public func discardAttachment(_ id: String) async throws {
        let request = AttachmentRequest.discard(id: id)
        let _: AnyReply = try await sessionsRequest(address(), request.command, fields: try request.fields)
    }
}

extension SessionsLink {
    /// One file at a time, since the host takes few open uploads from a connection. A kept connection that turns out to be closed is opened again and the file goes from its start.
    func upload(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment {
        let farewell = await connection.farewells
        return try await uploads.run {
            try Task.checkCancellation()
            // the host was let go while the file waited its turn
            guard await self.connection.farewells == farewell else { throw ControlError.closed }
            return try await self.connection.perform(self.address) { connection -> Result<HostAttachment, any Error> in
                do { return .success(try await self.send(file, on: connection, progress: progress)) } catch {
                    if error is ControlError || error is CancellationError { throw error }
                    return .failure(error) // the file could not be read: thrown here, it would end the connection
                }
            }
        }.get()
    }

    private nonisolated func send(_ file: URL, on connection: ServiceConnection, progress: @Sendable (Int64) -> Void) async throws -> HostAttachment {
        let reader = try FileHandle(forReadingFrom: file)
        defer { try? reader.close() }
        let size = ((try FileManager.default.attributesOfItem(atPath: file.path))[.size] as? NSNumber)?.int64Value ?? 0
        // a task of its own: a cancel must not lose the id, which is what takes the upload away
        let begun: BegunAttachment
        do {
            begun = try await Task { try await exchange(connection, .begin(name: file.lastPathComponent, size: size)) }.value
        } catch ControlError.badLine {
            // with no id only the end of its connection takes the upload away
            await connection.close()
            throw ControlError.badLine
        }
        do {
            for range in attachmentChunks(ofSize: size) {
                try Task.checkCancellation()
                guard let bytes = try reader.read(upToCount: Int(range.count)), Int64(bytes.count) == range.count else { throw CocoaError(.fileReadUnknown) }
                let received: ReceivedChunk = try await exchange(connection, .put(id: begun.attachment, offset: range.lowerBound, data: bytes.base64EncodedString()))
                await self.connection.answered(connection)
                progress(received.received)
            }
            let done: FinishedAttachment = try await exchange(connection, .finish(id: begun.attachment))
            return HostAttachment(id: begun.attachment, path: done.path)
        } catch {
            // the connection stays, so the host is told to drop what it has
            Task { let _: AnyReply = try await exchange(connection, .discard(id: begun.attachment)) }
            throw error
        }
    }

    private nonisolated func exchange<Reply: Decodable & Sendable>(_ connection: ServiceConnection, _ request: AttachmentRequest) async throws -> Reply {
        try await sessionsExchange(connection, request.command, fields: try request.fields, timeout: 30)
    }
}

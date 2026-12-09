import Foundation

// A file goes to the host in chunks (docs/specs/sessions-service.md, "Attachments"): `beginAttachment` says its name and size and gets an id, `putAttachmentChunk` sends the bytes in order,
// `finishAttachment` gets the path the host keeps the file at, and `discardAttachment` takes a file away again. A chunk is far under the 64 KiB frame of the remote connection and the
// host holds an upload with the connection that began it, so one upload is one connection, and a connection that goes takes what is not whole.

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
    /// Sends `file` to the host and answers where it keeps it. `progress` is told the bytes the host has, after each chunk. One connection carries the whole upload, and cancelling the task closes it, which makes the host drop
    /// what it has of the file. The file is read as it is when the upload begins: one that is shorter by the end (it changed meanwhile) fails.
    public func uploadAttachment(_ file: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> HostAttachment {
        let reader = try FileHandle(forReadingFrom: file)
        defer { try? reader.close() }
        let size = ((try FileManager.default.attributesOfItem(atPath: file.path))[.size] as? NSNumber)?.int64Value ?? 0
        let connection = try await ServiceConnection.open(address(), timeout: .seconds(10))
        do {
            let begun: BegunAttachment = try await exchange(connection, .begin(name: file.lastPathComponent, size: size))
            for range in attachmentChunks(ofSize: size) {
                try Task.checkCancellation()
                guard let bytes = try reader.read(upToCount: Int(range.count)), Int64(bytes.count) == range.count else { throw CocoaError(.fileReadUnknown) }
                let received: ReceivedChunk = try await exchange(connection, .put(id: begun.attachment, offset: range.lowerBound, data: bytes.base64EncodedString()))
                progress(received.received)
            }
            let done: FinishedAttachment = try await exchange(connection, .finish(id: begun.attachment))
            await connection.close()
            return HostAttachment(id: begun.attachment, path: done.path)
        } catch {
            await connection.close()
            throw error
        }
    }

    /// Takes an uploaded file away from the host, whole or not; a file that is not there is no error.
    public func discardAttachment(_ id: String) async throws {
        let target = address()
        let _: AnyReply = try await sessionsRequest(target, AttachmentRequest.discard(id: id).command, fields: try AttachmentRequest.discard(id: id).fields)
    }

    private func exchange<Reply: Decodable & Sendable>(_ connection: ServiceConnection, _ request: AttachmentRequest) async throws -> Reply {
        try await sessionsExchange(connection, request.command, fields: try request.fields, timeout: 30)
    }
}

import Foundation
import Testing
@testable import CarrierCore

@Test func closingEndsTheStreamAndASendAfterFails() async throws {
    let server = TestServer { connection in _ = connection.readLine() }
    defer { server.stop() }
    let transport = try UnixTransport.connect(path: server.path)
    transport.close()
    transport.close()
    for try await _ in transport.messages {}
    await #expect(throws: ControlError.closed) { try await transport.send(Data("{}".utf8)) }
}

@Test func aConnectionOverTheUnixTransportAsksAndIsAnswered() async throws {
    let server = TestServer { connection in
        connection.send(helloText + "\n")
        while let id = connection.readRequestId() { connection.send(ok(id, #"{"n":\#(id)}"#) + "\n") }
    }
    defer { server.stop() }
    let connection = try await ServiceConnection.open(try UnixTransport.connect(path: server.path))
    let first: Counted = try await connection.request("count", Ask(name: "x"))
    let second: Counted = try await connection.request("count", Ask(name: "x"))
    #expect(first.n == 1)
    #expect(second.n == 2)
    await connection.close()
}

/// A value two threads touch.
final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func set(_ new: Value) { lock.withLock { value = new } }
    func get() -> Value { lock.withLock { value } }
}

import Foundation
import Testing
@testable import CarrierCore

@Test func aMissingSocketFailsAtOnceAsClosed() {
    #expect(throws: ControlError.closed) { try UnixTransport.connect(path: "/tmp/cc-nobody-\(UUID().uuidString.prefix(8)).sock") }
}

@Test func aPathThatDoesNotFitIsRefusedAndNotACrash() {
    #expect(throws: ControlError.closed) { try UnixTransport.connect(path: "/tmp/" + String(repeating: "a", count: 200)) }
}

@Test func linesComeOutAsMessagesWhateverHowTheyAreCut() async throws {
    let server = TestServer { connection in
        connection.send(#"{"a":1}"# + "\n" + #"{"b":"#)
        usleep(30_000)
        connection.send("2}\n\n" + #"{"c":3}"# + "\n")
        _ = connection.readLine()
    }
    defer { server.stop() }
    let transport = try UnixTransport.connect(path: server.path)
    defer { transport.close() }
    var seen: [String] = []
    for try await message in transport.messages {
        seen.append(String(decoding: message, as: UTF8.self))
        if seen.count == 3 { break }
    }
    #expect(seen == [#"{"a":1}"#, #"{"b":2}"#, #"{"c":3}"#])
}

@Test func aMessageIsSentAsOneLine() async throws {
    let received = LockedBox<String?>(nil)
    let server = TestServer { connection in
        received.set(connection.readLine())
        connection.send(#"{"done":true}"# + "\n")
    }
    defer { server.stop() }
    let transport = try UnixTransport.connect(path: server.path)
    defer { transport.close() }
    try await transport.send(Data(#"{"cmd":"x"}"#.utf8))
    for try await _ in transport.messages { break }
    #expect(received.get() == #"{"cmd":"x"}"#)
}

@Test func whenTheServiceClosesTheStreamFinishes() async throws {
    let server = TestServer { connection in connection.send(#"{"a":1}"# + "\n") }
    defer { server.stop() }
    let transport = try UnixTransport.connect(path: server.path)
    var count = 0
    for try await _ in transport.messages { count += 1 }
    #expect(count == 1)
}

@Test func halfALineWhenTheServiceClosesIsABrokenConnection() async throws {
    let server = TestServer { connection in connection.send(#"{"a":"#) }
    defer { server.stop() }
    let transport = try UnixTransport.connect(path: server.path)
    await #expect(throws: ControlError.closed) { for try await _ in transport.messages {} }
}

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

import Foundation
import Testing
@testable import CarrierCore

private func opened(_ transport: ScriptedTransport, hello: String = helloText) async throws -> ServiceConnection {
    transport.say(hello)
    return try await ServiceConnection.open(transport)
}

@Test func readsTheHello() async throws {
    let connection = try await opened(ScriptedTransport())
    let hello = await connection.hello
    #expect(hello == .init(protocolVersion: 3, version: "9.9.9"))
}

@Test func anErrorWithNoIdIsAboutTheOldestRequestThatWaits() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let first = Task { () async throws -> Counted in try await connection.request("a", Ask(name: "a")) }
    let a = await transport.nextSent()
    let second = Task { () async throws -> Counted in try await connection.request("b", Ask(name: "b")) }
    let b = await transport.nextSent()
    transport.say(#"{"id":null,"ok":false,"error":"line too long","code":"request.tooLong"}"#)
    await #expect(throws: ControlError.remote(Refusal(code: "request.tooLong", text: "line too long"))) { try await first.value }
    transport.say(ok(try #require(b["id"] as? Int), #"{"n":2}"#))
    let gotsecond = try await second.value
    #expect(gotsecond == Counted(n: 2))
    _ = a
}

@Test func aConnectionReplyThatDoesNotDecodeIsABadLine() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    transport.say(ok(id, #"{"n":"seven"}"#))
    await #expect(throws: ControlError.badLine) { try await reply.value }
}

@Test func aProtocolTheAppDoesNotSpeakIsRefusedWithTheSideToUpdateAndTheTransportIsClosed() async throws {
    let transport = ScriptedTransport()
    transport.say(#"{"event":"hello","protocol":4}"#)
    await #expect(throws: ControlError.remote(.appOlder)) { try await ServiceConnection.open(transport) }
    #expect(transport.closes >= 1)
}

@Test func aFirstMessageThatIsNotAHelloIsABadLine() async throws {
    let transport = ScriptedTransport()
    transport.say(ok(1, "{}"))
    await #expect(throws: ControlError.badLine) { try await ServiceConnection.open(transport) }
}

@Test func aServiceThatSaysNothingTimesOutAtTheHello() async throws {
    let transport = ScriptedTransport()
    await #expect(throws: ControlError.timeout) { try await ServiceConnection.open(transport, timeout: .milliseconds(50)) }
    #expect(transport.closes >= 1)
}

@Test func aProbeAfterASignalGivesAConnectionWithAWaitingRequestLonger() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    await connection.probe()
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    await connection.probe()
    transport.say(ok(id, #"{"n":1}"#))
    _ = try await reply.value
    #expect(transport.probes == [.seconds(5), .seconds(15)])
}

// Notices: what the service says on its own (an `event` and no `id`)

private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var notices: [HostNotice] = []
    private var endings = 0
    var all: [HostNotice] { lock.withLock { notices } }
    var ended: Int { lock.withLock { endings } }
    func add(_ notice: HostNotice) { lock.withLock { notices.append(notice) } }
    func end() { lock.withLock { endings += 1 } }
}

@Test func anEventThatIsUnknownOrBadlyFormedIsIgnoredAndDoesNotAnswerARequestThatWaits() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let heard = Heard()
    await connection.observe(notice: { heard.add($0) }, ended: { heard.end() })
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    for line in [
        #"{"event":"somethingNew","x":1}"#, #"{"event":"changed","topic":"future","rev":1}"#, #"{"event":"changed","topic":"sessions"}"#,
        #"{"event":"changed","topic":"session","sessionId":"s1"}"#, #"{"event":"hello","protocol":3}"#,
    ] { transport.say(line) }
    transport.say(ok(id, #"{"n":4}"#))
    let got = try await reply.value
    #expect(got == Counted(n: 4) && heard.all.isEmpty && heard.ended == 0)
}


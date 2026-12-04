import Foundation
import Testing
@testable import CarrierCore

private func opened(_ transport: ScriptedTransport, hello: String = helloText) async throws -> ServiceConnection {
    transport.say(hello)
    return try await ServiceConnection.open(transport)
}

@Test func readsTheHelloAndTheCapabilities() async throws {
    let connection = try await opened(ScriptedTransport())
    let hello = await connection.hello
    #expect(hello == .init(protocolVersion: 1, version: "9.9.9", capabilities: ["list", "send"]))
}

@Test func aRequestCarriesItsIdItsCommandAndItsParametersAndDecodesTheReply() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let sent = await transport.nextSent()
    #expect(sent["cmd"] as? String == "count")
    #expect(sent["name"] as? String == "x")
    let id = try #require(sent["id"] as? Int)
    transport.say(ok(id, #"{"n":7}"#))
    let gotreply = try await reply.value
    #expect(gotreply == Counted(n: 7))
}

@Test func repliesAreGivenToTheirRequestWhateverTheOrderTheyComeIn() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let first = Task { () async throws -> Counted in try await connection.request("a", Ask(name: "a")) }
    let a = await transport.nextSent()
    let second = Task { () async throws -> Counted in try await connection.request("b", Ask(name: "b")) }
    let b = await transport.nextSent()
    transport.say(ok(try #require(b["id"] as? Int), #"{"n":2}"#))
    transport.say(ok(try #require(a["id"] as? Int), #"{"n":1}"#))
    let gotfirst = try await first.value
    #expect(gotfirst == Counted(n: 1))
    let gotsecond = try await second.value
    #expect(gotsecond == Counted(n: 2))
}

@Test func anErrorReplyIsTheServicesRefusalWithItsCodeAndParameters() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    transport.say(#"{"id":\#(id),"ok":false,"error":"no such session","code":"chat.sessionUnknown","params":{"id":"s1"}}"#)
    await #expect(throws: ControlError.remote(Refusal(code: "chat.sessionUnknown", params: ["id": "s1"], text: "no such session"))) { try await reply.value }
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

@Test func aRequestNobodyAnswersTimesOutAndItsLateReplyIsDropped() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let slow = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x"), timeout: .milliseconds(50)) }
    let late = try #require(await transport.nextSent()["id"] as? Int)
    await #expect(throws: ControlError.timeout) { try await slow.value }
    transport.say(ok(late, #"{"n":1}"#))
    let next = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "y")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    transport.say(ok(id, #"{"n":2}"#))
    let gotnext = try await next.value
    #expect(gotnext == Counted(n: 2))
}

@Test func aCancelledRequestStopsWaiting() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let task = Task { let _: Counted = try await connection.request("count", Ask(name: "x")) }
    _ = await transport.nextSent()
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func aConnectionReplyThatDoesNotDecodeIsABadLine() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    transport.say(ok(id, #"{"n":"seven"}"#))
    await #expect(throws: ControlError.badLine) { try await reply.value }
}

@Test func whenTheServiceGoesWhatWaitsFailsAndNothingIsAskedAfter() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let waiting = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    _ = await transport.nextSent()
    transport.end()
    await #expect(throws: ControlError.closed) { try await waiting.value }
    await #expect(throws: ControlError.closed) { let _: Counted = try await connection.request("count", Ask(name: "y")) }
    #expect(await connection.isOpen == false)
}

@Test func aProtocolTheAppDoesNotSpeakIsRefusedWithTheSideToUpdateAndTheTransportIsClosed() async throws {
    let transport = ScriptedTransport()
    transport.say(#"{"event":"hello","protocol":2}"#)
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

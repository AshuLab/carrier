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
    #expect(hello == .init(protocolVersion: 1, version: "9.9.9"))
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

@Test func aNoticeBetweenARequestAndItsReplyIsHeardAndTheReplyIsStillItsRequests() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let heard = Heard()
    await connection.observe(notice: { heard.add($0) }, ended: { heard.end() })
    let reply = Task { () async throws -> Counted in try await connection.request("count", Ask(name: "x")) }
    let id = try #require(await transport.nextSent()["id"] as? Int)
    transport.say(#"{"event":"changed","topic":"sessions","rev":5}"#)
    transport.say(#"{"event":"changed","topic":"session","sessionId":"s1","cursor":9}"#)
    transport.say(ok(id, #"{"n":3}"#))
    let got = try await reply.value
    #expect(got == Counted(n: 3))
    #expect(heard.all == [.sessions(rev: 5), .session(id: "s1", cursor: 9)])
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
        #"{"event":"changed","topic":"session","sessionId":"s1"}"#, #"{"event":"hello","protocol":1}"#,
    ] { transport.say(line) }
    transport.say(ok(id, #"{"n":4}"#))
    let got = try await reply.value
    #expect(got == Counted(n: 4) && heard.all.isEmpty && heard.ended == 0)
}

@Test func theObserverIsToldOnceWhenTheConnectionEndsWhoeverEndsIt() async throws {
    let transport = ScriptedTransport()
    let connection = try await opened(transport)
    let heard = Heard()
    await connection.observe(notice: { heard.add($0) }, ended: { heard.end() })
    transport.end()
    for _ in 0..<200 where heard.ended == 0 { try await Task.sleep(for: .milliseconds(5)) }
    #expect(heard.ended == 1)
    let own = ScriptedTransport()
    let closing = try await opened(own)
    let silent = Heard()
    await closing.observe(notice: { silent.add($0) }, ended: { silent.end() })
    await closing.close()
    try await Task.sleep(for: .milliseconds(50))
    // the kept connection closes one whose request failed before the reader saw the end: a loop that waits on it is woken all the same
    #expect(silent.ended == 1)
    await closing.close()
    #expect(silent.ended == 1)
    // a connection that already ended tells a new observer at once
    let late = Heard()
    await connection.observe(notice: { late.add($0) }, ended: { late.end() })
    #expect(late.ended == 1)
}

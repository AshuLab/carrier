import Foundation
import Synchronization
import Testing
@testable import CarrierCore

// The allowed hosts of a server (docs/adr/server/0126): the requests and replies of the golden file src/sessions/server.test.ts writes, and the fixture host that answers them.

private func golden() throws -> [String: [String: Any]] {
    let url = testPaths().fixtures.appendingPathComponent("chat-allowed-hosts.json")
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: [String: Any]])
}

/// A host that says `offers` as it is given and answers each request with the golden reply of `answering`, keeping what it was asked.
private final class Asked: Sendable {
    let lines = Mutex<[Data]>([])
}

private final class GoldenHost: Sendable {
    private let asked = Asked()
    let server: TestServer

    init(takesThem: Bool = true, answering: String) throws {
        let reply = try #require(try golden()[answering]?["reply"] as? [String: Any])
        let body = try JSONSerialization.data(withJSONObject: reply)
        let asked = asked
        server = TestServer { connection in
            connection.send(#"{"event":"hello","protocol":3,"pid":1,"startedAt":0,"version":"9.9.9"}"# + "\n")
            while let line = connection.readLine(), var request = (try? JSONSerialization.jsonObject(with: Data(line.utf8))) as? [String: Any], let id = request.removeValue(forKey: "id") as? Int {
                if request["cmd"] as? String == "offers" {
                    connection.send(#"{"id":\#(id),"ok":true,"data":{"rev":"r","agents":[],"accounts":[]\#(takesThem ? #","allowedHosts":true"# : "")}}"# + "\n")
                    continue
                }
                asked.lines.withLock { $0.append((try? JSONSerialization.data(withJSONObject: request, options: .sortedKeys)) ?? Data()) }
                var answer = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
                answer["id"] = id
                connection.send(String(decoding: (try? JSONSerialization.data(withJSONObject: answer)) ?? Data(), as: UTF8.self) + "\n")
            }
        }
    }

    var client: SessionsClient {
        let path = server.path
        return SessionsClient(socketPath: { path })
    }

    var requests: [NSDictionary] { asked.lines.withLock { $0 }.compactMap { (try? JSONSerialization.jsonObject(with: $0)) as? NSDictionary } }
}

private func request(_ name: String) throws -> NSDictionary { try #require(try golden()[name]?["request"] as? NSDictionary) }

private let mini = AllowedHost(serverId: "0b3c7a4e-5d6f-4a1b-8c9d-0e1f2a3b4c5d", name: "Mac mini", address: "ws://mac-mini.tail1234.ts.net:47770", hasToken: true)
private let token = String(repeating: "c0ffee", count: 10)

@Test func theAppAsksTheThreeRequestsAsTheGoldenFileSaysAndReadsTheHostsWithoutTheirTokens() async throws {
    let list = try GoldenHost(answering: "list")
    defer { list.server.stop() }
    #expect(try await list.client.allowedHosts() == [mini])
    #expect(list.requests == [try request("list")])

    let allow = try GoldenHost(answering: "allow")
    defer { allow.server.stop() }
    #expect(try await allow.client.allowHost(name: mini.name, address: mini.address, serverId: mini.serverId, token: token) == [mini])
    #expect(allow.requests == [try request("allow")])

    let again = try GoldenHost(answering: "again")
    defer { again.server.stop() }
    #expect(try await again.client.allowHost(name: "Studio", address: "ws://127.0.0.1:47771", serverId: mini.serverId, token: nil)?.first?.hasToken == false)
    #expect(again.requests == [try request("again")])

    let remove = try GoldenHost(answering: "remove")
    defer { remove.server.stop() }
    #expect(try await remove.client.removeAllowedHost(mini.serverId) == [])
    #expect(remove.requests == [try request("remove")])
}

@Test func aRefusedAllowSaysWhichRefusalItWas() async throws {
    let host = try GoldenHost(answering: "refused")
    defer { host.server.stop() }
    await #expect(throws: ControlError.remote(Refusal(code: "host.token", params: [:], text: "That host refused the token"))) {
        _ = try await host.client.allowHost(name: mini.name, address: mini.address, serverId: mini.serverId, token: token)
    }
}

@Test func aHostWhoseOffersDoNotSayItTakesAllowedHostsIsAskedNoneOfTheirRequests() async throws {
    let host = try GoldenHost(takesThem: false, answering: "list")
    defer { host.server.stop() }
    #expect(try await host.client.allowedHosts() == nil)
    #expect(try await host.client.allowHost(name: mini.name, address: mini.address, serverId: mini.serverId, token: nil) == nil)
    #expect(try await host.client.removeAllowedHost(mini.serverId) == nil)
    #expect(host.requests.isEmpty)
}

@Test func theFixtureHostAllowsListsReplacesAndRemovesAHost() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path)
    defer { server.stop() }
    let host = SessionsClient(socketPath: { server.sessionsSocketPath })
    #expect(try await host.allowedHosts() == [])
    #expect(try await host.allowHost(name: mini.name, address: mini.address, serverId: mini.serverId, token: token) == [mini])
    #expect(try await host.allowHost(name: "Studio", address: mini.address, serverId: mini.serverId, token: nil)?.map(\.name) == ["Studio"])
    #expect(try await host.allowedHosts()?.map(\.hasToken) == [false])
    #expect(try await host.removeAllowedHost(mini.serverId) == [])
}

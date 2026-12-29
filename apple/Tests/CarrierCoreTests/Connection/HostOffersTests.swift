import Foundation
import Testing
@testable import CarrierCore

private func golden() throws -> [String: Any] {
    let url = testPaths().fixtures.appendingPathComponent("chat-offers.json")
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

private func data(_ value: Any?) throws -> Data { try JSONSerialization.data(withJSONObject: try #require(value)) }

// The wire shape the Node service's own test checks (src/sessions/server.test.ts), read here by the app.

@Test func theGoldenReplyOfOffersIsWhatTheAppReadsAsTheOffersOfAHost() throws {
    let reply = try JSONDecoder().decode(OffersReply.self, from: try data((try golden()["reply"] as? [String: Any])?["data"]))
    let offers = reply.offers
    #expect(offers.rev == "9f3c1a07be42d815" && offers.agents.map(\.name) == ["claude", "work", "codex"])
    #expect(offers.allowsHosts)
    // the agent `work` runs on the account `claude-work`, which has the look the host gave it
    #expect(offers.account(of: "work") == "claude-work" && offers.harness(of: "work") == "claude")
    #expect(offers.identity(of: "work") == ProviderIdentity(icon: .briefcase, color: .indigo, label: "Work"))
    #expect(offers.shortName(of: "work") == "Work" && offers.shortName(of: "claude") == "claude")
    #expect(offers.accounts["claude-work"]?.displayName == "Claude at work")
    #expect(offers.identity(of: "codex") == ProviderIdentity(icon: nil, color: .teal, label: nil))
}

@Test func theGoldenNoticeOfOffersIsReadAndTheSubscribeNamesThem() throws {
    let notice = try #require(try golden()["notice"] as? [String: Any])
    #expect(HostNotice(line: try data(notice)) == .offers(rev: "b04e7d92c1a38f56"))
    #expect((try golden()["subscribe"] as? [String: Any])?["offers"] as? Bool == true)
    // a notice with no revision says nothing the app can use
    #expect(HostNotice(line: Data(#"{"event":"changed","topic":"offers"}"#.utf8)) == nil)
}

@Test func theGoldenAccountsSayWhetherTheHostFoundTheirProgramAndAnAgyOneFoundIsWhatAsksForTheModels() throws {
    let offers = try JSONDecoder().decode(OffersReply.self, from: try data((try golden()["reply"] as? [String: Any])?["data"])).offers
    #expect(offers.accounts["codex"]?.found == false && offers.accounts["claude-work"]?.found == true && offers.accounts["antigravity"]?.found == true)
    #expect(offers.hasFoundAccount(ofHarness: "agy") && offers.hasFoundAccount(ofHarness: "claude") && offers.hasFoundAccount(ofHarness: "codex") == false)
    // a host that does not say it (an account with no `found`) is not asked for models
    let silent = try JSONDecoder().decode(OffersReply.self, from: Data(#"{"rev":"r","agents":[],"accounts":[{"name":"ag","harness":"agy"}]}"#.utf8)).offers
    #expect(silent.hasFoundAccount(ofHarness: "agy") == false)
}

@Test func theGoldenReplyOfOffersSaysTheHostHasScratchSessionsAndAnOlderHostsOffersReadAsNone() throws {
    let offers = try JSONDecoder().decode(OffersReply.self, from: try data((try golden()["reply"] as? [String: Any])?["data"])).offers
    #expect(offers.scratch)
    // a host before scratch sessions leaves the field out, which is none; so does a host that says it false
    let older = try JSONDecoder().decode(OffersReply.self, from: Data(#"{"rev":"r","agents":[],"accounts":[]}"#.utf8)).offers
    #expect(older.scratch == false && HostOffers(rev: "r").scratch == false)
    #expect(try JSONDecoder().decode(OffersReply.self, from: Data(#"{"rev":"r","scratch":false,"agents":[],"accounts":[]}"#.utf8)).offers.scratch == false)
}

@Test func theGoldenReplyOfOffersSaysTheHostSteersAndAnOlderHostsOffersReadAsFalse() throws {
    let offers = try JSONDecoder().decode(OffersReply.self, from: try data((try golden()["reply"] as? [String: Any])?["data"])).offers
    #expect(offers.steers)
    // an older host leaves `steer` out, which reads as false; so does an explicit false or default init
    let older = try JSONDecoder().decode(OffersReply.self, from: Data(#"{"rev":"r","agents":[],"accounts":[]}"#.utf8)).offers
    #expect(older.steers == false && HostOffers(rev: "r").steers == false)
    #expect(try JSONDecoder().decode(OffersReply.self, from: Data(#"{"rev":"r","steer":false,"agents":[],"accounts":[]}"#.utf8)).offers.steers == false)
}

@Test func theGoldenSendSteerFixtureCarriesSteerTrueAndNotSteerableRefusal() throws {
    let url = testPaths().fixtures.appendingPathComponent("chat-send-steer.json")
    let fixture = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let request = try #require(fixture["request"] as? [String: Any])
    #expect(request["cmd"] as? String == "send")
    #expect(request["steer"] as? Bool == true)
    let refusal = try #require(fixture["refusal"] as? [String: Any])
    #expect(refusal["code"] as? String == "session.notSteerable")
}

private func harnessGolden() throws -> [String: Any] {
    let url = testPaths().fixtures.appendingPathComponent("chat-harness-models.json")
    return try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
}

@Test func theGoldenReplyOfHarnessModelsIsWhatTheAppReadsAsTheModelsOfAHarness() throws {
    let reply = try JSONDecoder().decode(HarnessModelsReply.self, from: try data((try harnessGolden()["reply"] as? [String: Any])?["data"]))
    #expect(reply.harness == "agy" && reply.options.map(\.id) == ["gemini-4-argon-low", "gemini-4-argon-high", "gpt-oss-120b-medium"])
    #expect(reply.options.first == ModelOption(id: "gemini-4-argon-low", label: "Gemini 4 Argon (Low)"))
    // what the picker draws from them: the families, with the levels the host listed
    #expect(agyFamilies(reply.options).map(\.id) == ["gemini-4-argon", "gpt-oss-120b"] && agyFamilies(reply.options)[0].levels == ["low", "high"])
}

@Test func theGoldenRefusalsOfHarnessModelsCarryTheCodesTheServiceThrows() throws {
    let refusals = try #require(try harnessGolden()["refusals"] as? [[String: Any]])
    #expect(refusals.compactMap { $0["code"] as? String } == ["models.noAccount", "models.failed", "models.timedOut"])
    #expect((try harnessGolden()["request"] as? [String: Any])?["harness"] as? String == "agy")
}

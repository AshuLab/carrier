import Foundation
import Testing
@testable import CarrierCore

private let config = settings("""
{
  "profiles": {"bot-a": {"kind": "forge", "agent": "acme-author"}, "me": {"kind": "gh"}},
  "agents": {
    "author": {"profile": "bot-a", "provider": "claude", "model": "sonnet", "effort": "high"},
    "reviewer": {"profile": "me", "provider": "codex", "model": "gpt-5", "effort": "low"}
  }
}
""")

// MARK: who

// The engine sends the key of `profiles`: a forge key is its bot, a `gh` key is no one's name, and a key the file lacks stays.
@Test func theKeyTheEngineSentIsReadAgainstTheConfigsProfiles() {
    let roles = RoleIdentities(config: config)
    #expect(roles.identity(profile: "bot-a", role: "author", model: nil).profile == "acme-author")
    #expect(roles.identity(profile: "me", role: "reviewer", model: nil).profile == nil)
    #expect(roles.identity(profile: "other-bot", role: "author", model: nil).profile == "other-bot")
    // no key: the role's bot; an empty one is none
    #expect(roles.identity(profile: nil, role: "author", model: nil).profile == "acme-author")
    #expect(roles.identity(profile: "", role: "author", model: nil).profile == nil)
}

@Test func theRolesEffortOnlyGoesToASessionThatRanOnTheRolesModel() {
    let roles = RoleIdentities(config: config)
    #expect(roles.identity(profile: nil, role: "author", model: "sonnet").effort == "high")
    // a failover to another model did not run with that effort
    #expect(roles.identity(profile: nil, role: "author", model: "gpt-5").effort == nil)
    #expect(roles.identity(profile: nil, role: "author", model: nil).effort == nil)
}

@Test func noConfigNamesNobody() {
    for roles in [RoleIdentities(config: nil), .none] {
        let identity = roles.identity(profile: nil, role: "author", model: "sonnet")
        #expect(identity.profile == nil && identity.effort == nil)
    }
}

@Test func aReplyFromAnEngineThatSendsAProfileDecodes() throws {
    let json = Data("""
    {"executionId":"x","stage":"ship","role":"author","round":null,"agent":{"harness":"claude","model":"m","provider":null},
     "status":"running","startedAt":1,"finishedAt":null,"resume":null,"profile":"acme-author"}
    """.utf8)
    #expect(try JSONDecoder().decode(SessionsReply.Session.self, from: json).profile == "acme-author")
}

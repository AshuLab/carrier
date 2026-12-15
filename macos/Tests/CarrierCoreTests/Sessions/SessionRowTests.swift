import Foundation
import Testing
@testable import CarrierCore

private func section(
    _ state: SessionSection.State = .done, id: String = "a", role: String = "Builder", place: String = "Ship", engineRole: String = "author",
    profile: String? = nil, account: String? = nil, model: String? = nil, effort: String? = nil, counts: SessionCounts? = nil,
    time: String? = "31m", result: ResultCard? = nil, failure: String? = nil, duration: Int? = nil
) -> SessionSection {
    SessionSection(
        id: id, state: state, agent: "Claude", initial: "C", role: role, place: place, counts: counts, timeLabel: time, openByDefault: false,
        result: result, failure: failure, engineRole: engineRole, profile: profile, account: account, model: model, effort: effort, durationMs: duration
    )
}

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

@Test func aSessionWithNoProfileKeepsTheToolsNameAndLeavesOutWhatItDoesNotKnow() {
    let text = sessionRowText(section(model: "sonnet"), bundle: english.bundle, locale: english.locale)
    #expect(text.name == "Claude")
    #expect(text.tool == nil)
    #expect(text.how == "sonnet")
    #expect(text.letter == "C")
    #expect(text.identified == false)
    #expect(sessionRowText(section(), bundle: english.bundle, locale: english.locale).how.isEmpty)
    // an empty profile is none
    #expect(sessionRowText(section(profile: ""), bundle: english.bundle, locale: english.locale).name == "Claude")
}

// The engine sends the key of `profiles`: a forge key is its bot, a `gh` key is no one's name, and a key the file lacks stays.
@Test func theKeyTheEngineSentIsReadAgainstTheConfigsProfiles() {
    let roles = RoleIdentities(config: config)
    #expect(roles.resolved(section(engineRole: "author", profile: "bot-a")).profile == "acme-author")
    #expect(roles.resolved(section(engineRole: "reviewer", profile: "me")).profile == nil)
    #expect(roles.resolved(section(engineRole: "author", profile: "other-bot")).profile == "other-bot")
}

@Test func theRolesEffortOnlyGoesToASessionThatRanOnTheRolesModel() {
    let roles = RoleIdentities(config: config)
    #expect(roles.resolved(section(model: "sonnet")).effort == "high")
    // a failover to another model did not run with that effort
    #expect(roles.resolved(section(model: "gpt-5")).effort == nil)
    #expect(roles.resolved(section(model: "sonnet", effort: "max")).effort == "max")
    #expect(roles.resolved(section()).effort == nil)
}

@Test func noConfigNamesNobody() {
    #expect(RoleIdentities(config: nil).resolved(section()) == section())
    #expect(RoleIdentities.none.resolved(section()) == section())
}

@Test func aReplyFromAnEngineThatSendsAProfileDecodes() throws {
    let json = Data("""
    {"executionId":"x","stage":"ship","role":"author","round":null,"agent":{"harness":"claude","model":"m","provider":null},
     "status":"running","startedAt":1,"finishedAt":null,"resume":null,"profile":"acme-author"}
    """.utf8)
    #expect(try JSONDecoder().decode(SessionsReply.Session.self, from: json).profile == "acme-author")
}

// MARK: the summary line

private func text(_ summary: SessionSummary) -> String { summary.text(bundle: english.bundle, locale: english.locale) }

// MARK: earlier sessions

private func many(_ count: Int) -> [SessionSection] {
    let roles = ["Builder", "Reviewer", "Fixer"]
    return (0..<count).map { section(.done, id: "s\($0)", role: roles[$0 % 3], duration: 15 * 60_000) }
}

@Test func upToFiveSessionsAreAllShownAndTheSixthCutsTheOldestBehindARow() {
    for count in 0...5 {
        let split = earlierSessions(many(count))
        #expect(split.earlier == nil)
        #expect(split.recent.count == count)
    }
    let six = earlierSessions(many(6))
    #expect(six.earlier?.sections.map(\.id) == ["s0"])
    #expect(six.recent.map(\.id) == ["s1", "s2", "s3", "s4", "s5"])
    let twelve = earlierSessions(many(12))
    #expect(twelve.earlier?.sections.count == 7)
    #expect(twelve.recent.map(\.id) == (7..<12).map { "s\($0)" })
}

@Test func theEarlierRowSaysHowManyWhichRolesOnceEachAndTheTimeTogether() {
    let earlier = EarlierSessions(sections: Array(many(4)))
    #expect(earlier.title(bundle: english.bundle, locale: english.locale) == "4 earlier sessions")
    #expect(earlier.detail == "Builder, Reviewer, Fixer · 1h 00m")
    #expect(earlier.label(bundle: english.bundle, locale: english.locale) == "4 earlier sessions, Builder, Reviewer, Fixer · 1h 00m")
    let one = EarlierSessions(sections: [section(role: "Builder", duration: 31 * 60_000)])
    #expect(one.title(bundle: english.bundle, locale: english.locale) == "1 earlier session")
    #expect(one.detail == "Builder · 31m")
    // no time known: the roles alone
    #expect(EarlierSessions(sections: [section(role: "Fixer")]).detail == "Fixer")
}

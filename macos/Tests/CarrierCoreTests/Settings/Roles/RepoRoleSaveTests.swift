import Foundation
import Testing
@testable import CarrierCore

// What the Roles page checks of a repo's role while the person types, and what it reads of the accounts. The write is the engine's (src/config/role-edit.ts).

private let accounts = ["claude", "codex", "agy"]
private let base = #"""
{"profiles": {"author": {"kind": "gh"}, "reviewer": {"kind": "gh"}, "other": {"kind": "gh"}},
 "agents": {"author": {"profile": "author", "provider": "claude", "model": "m"}, "reviewer": {"profile": "reviewer", "provider": "codex", "model": "m"}},
 "repos": [{"name": "a/b", "extra": true}, {"name": "c/d"}]}
"""#

@Test func aNameThatIsNotDeclaredIsSaidInWordsWhileTheFieldsAreChecked() {
    let profiles = ["author", "reviewer", "other"]
    func problems(_ fields: RoleFields) -> [String] { fields.normalized().problems(profiles: profiles, accounts: accounts, bundle: english.bundle, locale: english.locale) }
    #expect(problems(RoleFields(profile: "ghost")) == ["Identity “ghost” is not declared in profiles. Pick another one."])
    #expect(problems(RoleFields(provider: "ollama")) == ["Provider “ollama” is not an account of providers.json. Pick another one."])
    #expect(problems(RoleFields(effort: "ultra")) == ["Effort must be one of low, medium, high, xhigh, max."])
    #expect(problems(RoleFields(persona: RolePersona(name: String(repeating: "x", count: 41)))) == ["The persona’s name is one line of up to 40 characters."])
    #expect(problems(RoleFields(profile: "author", provider: "claude", model: " m ", effort: "high")).isEmpty)
    // a model of only spaces is none
    #expect(RoleFields(model: "   ").normalized().model == nil)
}

@Test func theSameIdentityOnAuthorAndReviewerIsAcceptedAndTheSignatureNoteSaysSo() throws {
    let roles = repoRoles(config: settings(base), repo: "a/b")
    #expect(signatureNote(roles.rows, bundle: english.bundle, locale: english.locale) == nil)
    let same = base.replacingOccurrences(of: #""profile": "reviewer""#, with: #""profile": "author""#)
    let after = repoRoles(config: settings(same), repo: "a/b")
    #expect(signatureNote(after.rows, bundle: english.bundle, locale: english.locale)?.contains("signature will show it") == true)
}

@Test func theAccountsAreThoseTheHostListsOrTheThreeDefaultsOfAHostWithNoFile() throws {
    // a host that did not answer lists none
    #expect(declaredAccounts(nil).isEmpty)
    let none = try JSONDecoder().decode(HostProviders.self, from: Data(#"{"fileExists":false,"accounts":[{"name":"claude","harness":"claude","found":true,"state":"ready"},{"name":"codex","harness":"codex","found":true,"state":"ready"},{"name":"agy","harness":"agy","found":false,"state":"missing"}],"unadded":[],"servers":[]}"#.utf8))
    #expect(declaredAccounts(none) == ["agy", "claude", "codex"])
    let mine = try JSONDecoder().decode(HostProviders.self, from: Data(#"{"fileExists":true,"accounts":[{"name":"work","harness":"claude","found":true,"state":"ready"},{"name":"home","harness":"codex","found":true,"state":"ready"}],"unadded":[],"servers":[]}"#.utf8))
    #expect(declaredAccounts(mine) == ["home", "work"])
}

@Test func eachAccountGetsTheIconOfTheHarnessItRuns() throws {
    let json = #"{"fileExists":true,"accounts":[{"name":"pro","harness":"claude","found":true,"state":"ready"},{"name":"codex","harness":"codex","found":true,"state":"ready"},{"name":"agy","harness":"agy","found":true,"state":"ready"},{"name":"teams","harness":"claude","found":true,"state":"ready"},{"name":"bare","harness":"bare","found":false,"state":"missing"}],"unadded":[],"servers":[]}"#
    let reply = try JSONDecoder().decode(HostProviders.self, from: Data(json.utf8))
    #expect(accountIcons(reply) == ["pro": "claude", "codex": "codex", "agy": "antigravity", "teams": "claude", "bare": "bare"])
    #expect(accountIcons(nil).isEmpty)
}

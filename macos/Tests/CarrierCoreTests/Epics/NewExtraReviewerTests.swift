import Foundation
import Testing
@testable import CarrierCore

// The Add draft of the Roles page: that nothing is sent until the reviewer has a name, a type, an identity, an account and a model, what the screen says meanwhile, and what the Persona, Skills and steps groups keep in it until Add.
// What the engine refuses (a name another reviewer has) is the engine's (src/config/role-edit.ts) and the fixture engine's (`FixtureServerTests`).

private let config = #"""
{"profiles": {"acme-author": {"kind": "forge", "agent": "acme-author"}},
 "agents": {"author": {"profile": "acme-author", "provider": "claude", "model": "m"},
            "reviewer": {"profile": "acme-author", "provider": "codex", "model": "gpt-5"},
            "extraReviewers": {"seguridad": {"type": "security", "name": "Seguridad", "profile": "acme-author", "provider": "claude", "model": "m"}}},
 "failover": {"roles": {"reviewer": [{"provider": "claude", "model": "opus"}]}}}
"""#

private func page() throws -> RolesPage {
    try rolesPage(config: settings(config), accounts: defaultAccounts, bots: ForgeBots(names: ["acme-author"], note: nil), bundle: english.bundle, locale: english.locale)
}

@Test func theTypeStartsOnGeneralAndTheDraftIsCompleteOnlyWithNameTypeIdentityAccountAndModel() {
    var draft = NewExtraReviewer()
    #expect(draft.type == "general" && draft.isComplete == false && draft.missing == [.name, .identity, .account, .model] && draft.request == nil)
    draft.name = "  Accesibilidad "
    draft.apply(.bot("acme-author"))
    draft.apply(.effort("low"))
    draft.apply(.model("   "))
    #expect(draft.missing == [.account, .model])
    draft.apply(.provider("codex"))
    #expect(draft.isComplete == false)
    draft.apply(.model(" gpt-5 "))
    // the whole entry goes in one request, as it was chosen (the engine trims)
    #expect(draft.isComplete && draft.request == ExtraReviewerDraft(name: "  Accesibilidad ", type: "general", identity: .bot("acme-author"), provider: "codex", model: " gpt-5 ", effort: "low"))
    draft.type = " "
    #expect(draft.missing == [.type] && draft.request == nil)
}

@Test func theScreenSaysWhatIsMissingAndThatNothingIsWrittenUntilThen() {
    var draft = NewExtraReviewer()
    #expect(draft.hint(bundle: english.bundle, locale: english.locale) == "Not saved yet. It needs a name, an identity, an account and a model; nothing is written until it has them, and leaving this screen drops it.")
    #expect(draft.hint(bundle: spanish.bundle, locale: spanish.locale) == "Sin guardar todavía. Necesita un nombre, una identidad, una cuenta y un modelo; no se escribe nada hasta que los tenga, y al salir de esta pantalla se descarta.")
    draft.name = "Docs"
    draft.apply(.gh)
    draft.apply(.provider("codex"))
    #expect(draft.hint(bundle: english.bundle, locale: english.locale) == "Not saved yet. It needs a model; nothing is written until it has them, and leaving this screen drops it.")
    draft.apply(.model("gpt-5"))
    #expect(draft.hint(bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theDraftIsShownBeforeTheLeadWithTheReviewersStepsAndNoKey() throws {
    var draft = NewExtraReviewer()
    draft.name = "Docs"
    draft.apply(.bot("acme-author"))
    let found = try page()
    let shown = draft.row(in: found, bundle: english.bundle, locale: english.locale)
    #expect(shown.drafting && shown.slot == .draft && shown.title(bundle: english.bundle, locale: english.locale) == "Docs" && shown.type == "general")
    #expect(shown.identity == .forge("acme-author") && shown.fields.profile == "acme-author" && shown.ownSteps == false && shown.steps.map(\.text) == ["claude · opus"])
    #expect(found.adding(shown).rows.map(\.slot) == [.author, .reviewer, .extra(key: "seguridad"), .draft, .lead])
    // a place's name that is the draft's can never be a key
    #expect(RoleSlot(name: RoleSlot.draftPlaceName) == nil)
}

@Test func aNameAnotherReviewerHasIsRefusedBeforeAnythingIsSentWhateverItsCaseAndSaysSo() throws {
    var draft = NewExtraReviewer()
    draft.apply(.gh)
    draft.apply(.provider("codex"))
    draft.apply(.model("gpt-5"))
    let found = try page()
    // the name of the Reviewer or of the Author is not another reviewer's: the engine's rule is among the extra reviewers
    for name in ["Reviewer", "", "Seguridad API"] {
        draft.name = name
        #expect(draft.nameTaken(in: found) == false)
    }
    for name in ["Seguridad", " seguridad ", "SEGURIDAD"] {
        draft.name = name
        #expect(draft.nameTaken(in: found) && draft.isComplete)
        #expect(draft.hint(in: found, bundle: english.bundle, locale: english.locale) == "Another reviewer here is already called \(name.trimmingCharacters(in: .whitespaces)). Pick another name.")
    }
    // the reviewer being added is not a reviewer of the page: the shown draft never collides with itself
    draft.name = "Docs"
    #expect(draft.nameTaken(in: found.adding(draft.row(in: found))) == false && draft.hint(in: found) == nil)
    #expect(draft.hint(in: found, bundle: spanish.bundle, locale: spanish.locale) == nil)
    draft.name = "seguridad"
    #expect(draft.hint(in: found, bundle: spanish.bundle, locale: spanish.locale) == "Otro revisor de aquí ya se llama seguridad. Elige otro nombre.")
}

@Test func whatThePersonaSkillsAndStepsGroupsSendIsKeptInTheDraftAndGoesAfterTheEntryIsWritten() throws {
    var draft = NewExtraReviewer()
    let step = FailoverStep(provider: "claude", model: "opus", effort: nil)
    // the groups of the screen send the requests of `RoleSlot.draft`, which has no key: the draft keeps them
    let kept = [
        draft.record(RoleSlot.draft.persona(name: "Ana", prompt: nil)),
        draft.record(RoleSlot.draft.skill(.review, typed: " my-review ")),
        draft.record(RoleSlot.draft.failover(first: step, second: nil)),
    ]
    #expect(kept == [true, true, true])
    // anything else is not the draft's to keep
    let notKept = [draft.record(RoleSlot.reviewer.persona(name: "Ana", prompt: nil)), draft.record(.extraReviewerPersona(key: "docs", name: "Ana", prompt: nil))]
    #expect(notKept == [false, false])

    let slot = RoleSlot.extra(key: "docs")
    #expect(draft.followUps(for: slot) == [
        .extraReviewerPersona(key: "docs", name: "Ana", prompt: nil),
        .extraReviewerSkills(key: "docs", [.review: "my-review"]),
        .extraReviewerFailover(key: "docs", first: step, second: nil),
    ])
    // a fixed role has no entry of this kind to write into
    #expect(draft.followUps(for: .reviewer).isEmpty)

    // the screen shows what was filled in: the persona, its own steps, the skill typed and Solve's for the stage left alone
    let shown = draft.row(in: try page(), bundle: english.bundle, locale: english.locale)
    #expect(shown.fields.persona == RolePersona(name: "Ana", prompt: nil) && shown.ownSteps && shown.steps == [step])
    let stages = shown.resolvedStages(bundle: english.bundle, locale: english.locale)
    #expect(stages.map(\.skill) == [StageSkill(name: "my-review", origin: .role), StageSkill(name: "code-post", origin: .solve)])
}

@Test func pickingSolvesDefaultForAStageOfTheDraftPutsTheStageBackToSolvesAndSendsNothingForIt() throws {
    var draft = NewExtraReviewer()
    _ = draft.record(RoleSlot.draft.skill(.review, typed: "my-review"))
    _ = draft.record(RoleSlot.draft.skill(.publish, typed: "none"))
    #expect(draft.skills == [.review: "my-review", .publish: "none"])
    // the picker's Solve's default row writes Solve's name for the stage, bare or as `solve:` spells it, and a typed `/` is dropped
    _ = draft.record(RoleSlot.draft.skill(.review, typed: "code-review"))
    _ = draft.record(RoleSlot.draft.skill(.publish, typed: "/solve:code-post"))
    #expect(draft.skills.isEmpty && draft.followUps(for: .extra(key: "docs")).isEmpty)
    let stages = draft.row(in: try page(), bundle: english.bundle, locale: english.locale).resolvedStages(bundle: english.bundle, locale: english.locale)
    #expect(stages.map(\.skill) == [StageSkill(name: "code-review", origin: .solve), StageSkill(name: "code-post", origin: .solve)])
    // Solve's name for the other stage is a skill of its own for this one
    _ = draft.record(RoleSlot.draft.skill(.review, typed: "code-post"))
    #expect(draft.skills == [.review: "code-post"])
}

@Test func clearingAFieldOfTheDraftTakesItOutOfWhatGoesAfterTheEntryAndAnEmptyDraftSendsNothing() {
    var draft = NewExtraReviewer()
    #expect(draft.followUps(for: .extra(key: "docs")).isEmpty)
    _ = draft.record(RoleSlot.draft.persona(name: "Ana", prompt: "Be brief"))
    _ = draft.record(RoleSlot.draft.skill(.publish, typed: "none"))
    _ = draft.record(RoleSlot.draft.failover(first: FailoverStep(provider: "claude", model: "opus", effort: nil), second: nil))
    // both texts of the persona taken out, a stage typed empty, the steps switched off: each goes back to what the file would give it
    _ = draft.record(RoleSlot.draft.persona(name: nil, prompt: nil))
    _ = draft.record(RoleSlot.draft.skill(.publish, typed: ""))
    _ = draft.record(RoleSlot.draft.failover(first: nil, second: nil))
    #expect(draft.persona == nil && draft.skills.isEmpty && draft.first == nil && draft.followUps(for: .extra(key: "docs")).isEmpty)
}

@MainActor @Test func withTheEngineOffTheHostGetsTheEntryAndThenThePersonaSkillsAndStepsTheDraftKeptAndARefusalOfOneIsItsOwn() async throws {
    let server = try FixtureServer(fixtures: testPaths().fixtures.path, engineRunning: false)
    defer { server.stop() }
    let sender = EngineConfigSender(hostAddress: { .unix(path: server.sessionsSocketPath) })
    let status = ReloadStatus(reload: { .nobody })
    var draft = NewExtraReviewer()
    draft.name = "Docs"
    draft.apply(.gh)
    draft.apply(.provider("codex"))
    draft.apply(.model("gpt-5"))
    _ = draft.record(RoleSlot.draft.persona(name: "Ana", prompt: nil))
    _ = draft.record(RoleSlot.draft.skill(.review, typed: "my-review"))
    _ = draft.record(RoleSlot.draft.failover(first: FailoverStep(provider: "claude-work"), second: nil))
    #expect(await saveEngineConfig(.addExtraReviewer(try #require(draft.request)), send: sender.send, status: status) == .saved)
    #expect(status.outcome == .nobody)
    // the key the host gave is the one its name makes, and each of the three goes to it as its own request
    let followUps = draft.followUps(for: .extra(key: "docs"))
    #expect(followUps.count == 3)
    for change in followUps { #expect(await saveEngineConfig(change, send: sender.send, status: status) == .saved) }
    #expect(server.sessionsRequests["addExtraReviewer"] == 1 && server.sessionsRequests["editPersona"] == 1 && server.sessionsRequests["editSkills"] == 1 && server.sessionsRequests["editFailover"] == 1)
    #expect(server.engineRequests.isEmpty)
    // a refusal of one of them is the words of the host, which the screen says under that group
    let refused = await saveEngineConfig(.extraReviewerPersona(key: "docs", name: String(repeating: "x", count: 41), prompt: nil), send: sender.send, status: status, bundle: english.bundle, locale: english.locale)
    #expect(refused.problem != nil && refused != .saved)
    #expect(server.sessionsRequests["editPersona"] == 2)
}

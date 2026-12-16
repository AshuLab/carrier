import Foundation
import Testing

@testable import CarrierCore

// The Roles page in Spanish (design/copy/es.json): the roles and what they do, a role's summary and identity, the readiness lines with their plural, the
// stages, the notes about the registry and the signature, and what the engine would refuse in a role's fields. The English words are asserted in the other
// files of this folder, with `english`.

private let b = spanish.bundle
private let l = spanish.locale

private func config(author: String = #"{"profile": "acme-author", "provider": "claude", "model": "sonnet", "effort": "high"}"#,
                    reviewer: String = #"{"profile": "acme-reviewer", "provider": "codex", "model": "gpt-5"}"#,
                    lead: String? = #"{"profile": "acme-lead", "provider": "claude", "model": "opus"}"#) -> String {
    """
    {"profiles": {"acme-author": {"kind": "forge", "agent": "acme-author"}, "acme-reviewer": {"kind": "forge", "agent": "acme-reviewer"},
                  "acme-lead": {"kind": "forge", "agent": "acme-lead"}, "me": {"kind": "gh"}},
     "agents": {"author": \(author), "reviewer": \(reviewer)\(lead.map { ", \"leadReviewer\": \($0)" } ?? "")}}
    """
}

private let bots = ForgeBots(names: ["acme-author", "acme-reviewer", "acme-lead"], note: nil)

private func page(_ json: String, bots: ForgeBots = bots) throws -> RolesPage {
    try rolesPage(config: settings(json), accounts: defaultAccounts, bots: bots, bundle: b, locale: l)
}

private func readiness(_ json: String) throws -> RolesReadiness { rolesReadiness(try page(json), bundle: b, locale: l) }

@Test func theRolesAndWhatEachOneDoesAreNamedInSpanish() {
    #expect(AgentRole.allCases.map { $0.title(bundle: b, locale: l) } == ["Autor", "Revisor", "Revisor líder"])
    #expect(AgentRole.author.purpose(bundle: b, locale: l) == "Escribe el código del epic y responde al revisor")
    #expect(AgentRole.reviewer.purpose(bundle: b, locale: l) == "Revisa el pull request final")
    #expect(AgentRole.leadReviewer.purpose(bundle: b, locale: l).hasPrefix("Opcional."))
}

@Test func aRolesSummaryHeadlineAndIdentitySaySpanishWordsAroundTheConfigsOwn() throws {
    let found = try page(config(lead: nil))
    let author = try #require(found.rows.first { $0.role == .author })
    #expect(author.title(bundle: b, locale: l) == "Autor" && author.summary(bundle: b, locale: l) == "acme-author · claude · sonnet · high")
    #expect(author.identityDetail(bundle: b, locale: l) == "Un bot de Agent Forge")
    let lead = try #require(found.rows.first { $0.role == .leadReviewer })
    #expect(lead.summary(bundle: b, locale: l) == "Desactivado" && lead.headline(bundle: b, locale: l) == "Desactivado")
    #expect(lead.identityDetail(bundle: b, locale: l) == "Sin definir")
    let own = try page(#"{"profiles": {"me": {"kind": "gh"}}, "agents": {"author": {"profile": "me", "provider": "claude", "model": "m"}}}"#, bots: forgeBots(agents: nil))
    #expect(try #require(own.rows.first { $0.role == .author }).identityDetail(bundle: b, locale: l) == "Tu sesión de gh")
    let gone = try page(config(), bots: ForgeBots(names: ["acme-author"], note: nil))
    #expect(try #require(gone.rows.first { $0.role == .reviewer }).identityDetail(bundle: b, locale: l) == "“acme-reviewer” no es una de tus identidades; se conserva")
}

@Test func theReadinessSaysItsLinesInSpanish() throws {
    let whole = try readiness(config())
    #expect(whole.title == "Los tres roles están configurados" && whole.notes == ["Cada uno tiene una identidad, una cuenta y un modelo."])
    let two = try readiness(config(lead: nil))
    #expect(two.title == "El autor y el revisor están configurados" && two.notes == ["El revisor líder está desactivado."])
}

@Test func whatIsWrongWithARoleIsSaidInSpanishAndNamesItsRole() throws {
    let nothing = try readiness(config(author: "{}"))
    #expect(nothing.problems.filter { $0.role == .author }.map(\.text) == ["todavía no tiene identidad.", "todavía no tiene cuenta.", "todavía no tiene modelo."])
    #expect(nothing.notes.first == "Autor: todavía no tiene identidad.")
    let gone = try readiness(config(reviewer: #"{"profile": "gone", "provider": "codex", "model": "gpt-5"}"#))
    #expect(gone.notes.first == "Revisor: la identidad “gone” no es una de tus identidades. Elige otra.")
    let unknown = try rolesPage(config: settings(config()), accounts: declaredAccounts(hostProviders(fileJSON: #"{"providers": {"claude": {"harness": "claude"}}}"#)), bots: bots, bundle: b, locale: l)
    #expect(rolesReadiness(unknown, bundle: b, locale: l).problems.map(\.text).contains("la cuenta “codex” no está en Proveedores."))
}

@Test func theStagesOfARoleAreSaidInSpanishWithTheSkillTheEngineRuns() {
    let author = AgentRole.author.stages(bundle: b, locale: l)
    #expect(author.map(\.title) == ["Primera pasada", "Respuesta a una revisión"] && author.map(\.skill) == ["ship", "code-resolve"])
    #expect(author[0].detail == "Drena el epic en su propio worktree y deja abierto el pull request final")
    let reviewer = AgentRole.reviewer.stages(bundle: b, locale: l)
    #expect(reviewer.map(\.title) == ["Revisión", "Publicar los hallazgos"] && reviewer[1].detail == "Publica los hallazgos en el pull request")
    #expect(AgentRole.leadReviewer.stages(bundle: b, locale: l).map(\.title) == ["Revisión del líder", "Publicar y aprobar"])
    #expect(Copy.rolesRailPasses(rounds: 3, bundle: b, locale: l) == "Cuando todos los revisores coinciden · hasta 3 rondas con el autor")
}

@Test func whatTheEngineWouldRefuseInARolesFieldsIsSaidInSpanish() {
    let fields = RoleFields(profile: "ghost", provider: "nope", effort: "huge", persona: RolePersona(name: String(repeating: "a", count: 41), prompt: String(repeating: "p", count: 4001)))
    let problems = fields.problems(profiles: ["me"], accounts: ["claude"], bundle: b, locale: l)
    #expect(problems == [
        "La identidad “ghost” no es una de tus identidades. Elige otra.",
        "El proveedor “nope” no es una cuenta de Proveedores. Elige otro.",
        "El esfuerzo debe ser uno de \(roleEfforts.joined(separator: ", ")).",
        "El nombre de la persona es una línea de hasta 40 caracteres.",
        "El prompt de la persona tiene hasta 4000 caracteres.",
    ])
}

@Test func theFailoverNoteCountsTheStepsTheFileKeepsWithTheOneOfThePlural() {
    #expect(Copy.rolesMoreSteps(count: 1, bundle: b, locale: l) == "El archivo tiene 1 paso más, conservados y probados en orden.")
    #expect(Copy.rolesMoreSteps(count: 3, bundle: b, locale: l) == "El archivo tiene 3 pasos más, conservados y probados en orden.")
}

@Test func theSkillsGroupSaysItsOneLineFooterAndItsNewSkillRowInSpanishAndInEnglish() {
    #expect(Copy.rolesSkillsFooter(bundle: b, locale: l) == "Un cambio se aplica a los epics que empiecen desde ahora.")
    #expect(Copy.rolesSkillsFooter(bundle: english.bundle, locale: english.locale) == "A change applies to the epics that start from now on.")
    #expect(Copy.rolesSkillsNewTitle(bundle: b, locale: l) == "Escribir una skill")
}

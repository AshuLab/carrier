import Foundation
import Testing

@testable import CarrierCore

// The preparation steps and the plan of an epic in Spanish (design/copy/es.json): each pure function that builds a sentence says its Spanish
// words, and every plural and select it uses has a Spanish case asserted, as does each key a view calls by itself.

private let b = spanish.bundle
private let l = spanish.locale
// MARK: preparation, files and plan

private func step(_ id: Int, _ step: String, _ status: String, action: String? = nil) -> ChatEvent {
    ChatEvent(id: id, at: id, kind: "step", status: status, step: step, action: action, when: action == nil ? nil : "afterClone")
}

@Test func eachPreparationStepSaysWhereItStandsInSpanish() {
    let names = ["clone", "fetch", "project", "worktree", "checkout", "agent", "message", "deploy"]
    func lines(_ status: String) -> [String] {
        preparationSteps(names.enumerated().map { step($0.offset + 1, $0.element, status) }, bundle: b, locale: l).map(\.line)
    }
    #expect(lines("running") == [
        "Clonando el repositorio…", "Actualizando el repositorio…", "Creando el proyecto…", "Creando el worktree…", "Cambiando a la rama…", "Iniciando el agente…",
        "Esperando la respuesta del agente…", "Trabajando en deploy…",
    ])
    #expect(lines("done") == [
        "Repositorio clonado", "Repositorio actualizado", "Proyecto creado", "Worktree creado", "Cambiado a la rama", "Agente iniciado", "El agente respondió", "Terminó deploy",
    ])
    #expect(lines("failed") == [
        "No se pudo clonar el repositorio", "No se pudo actualizar el repositorio", "No se pudo crear el proyecto", "No se pudo crear el worktree", "No se pudo cambiar a la rama",
        "No se pudo iniciar el agente", "El agente no respondió", "No se pudo terminar deploy",
    ])
    func action(_ status: String, _ name: String?) -> String? {
        preparationSteps([step(1, "action", status, action: name)], bundle: b, locale: l).first?.line
    }
    #expect(["running", "done", "failed"].map { action($0, "Install") } == ["Ejecutando Install…", "Se ejecutó Install", "Install falló"])
    #expect(["running", "done", "failed"].map { action($0, nil) } == ["Ejecutando una acción…", "Se ejecutó una acción", "Una acción falló"])
}

@Test func theGroupOfAFailedPreparationSaysSoInSpanish() {
    #expect(Copy.epicsPrepFailed(bundle: b, locale: l) == "No se pudo preparar la sesión")
}

@Test func theLeadReviewerSwitchSaysWhatIsMissingInSpanish() {
    var draft = LeadReviewerDraft()
    #expect(draft.hint(bundle: b, locale: l) == "Elige una identidad, un proveedor y un modelo para activarlo. No se escribe nada hasta entonces.")
    draft.apply(.bot("acme-lead"))
    #expect(draft.hint(bundle: b, locale: l) == "Elige un proveedor y un modelo para activarlo. No se escribe nada hasta entonces.")
    draft.apply(.provider("codex"))
    #expect(draft.hint(bundle: b, locale: l) == "Elige un modelo para activarlo. No se escribe nada hasta entonces.")
}

// MARK: the keys a view calls by itself

@Test func theCountsAViewWritesAreSpanishInTheirSingularAndPluralCases() {
    #expect(Copy.epicsItems(count: 1, bundle: b, locale: l) == "1 elemento" && Copy.epicsItems(count: 3, bundle: b, locale: l) == "3 elementos")
    #expect(Copy.epicsBlockers(count: 1, bundle: b, locale: l) == "1 bloqueante" && Copy.epicsBlockers(count: 0, bundle: b, locale: l) == "0 bloqueantes")
    #expect(Copy.epicsSuggestions(count: 1, bundle: b, locale: l) == "1 sugerencia" && Copy.epicsSuggestions(count: 4, bundle: b, locale: l) == "4 sugerencias")
    #expect(Copy.epicsRepos(count: 1, bundle: b, locale: l) == "1 repo" && Copy.epicsRepos(count: 2, bundle: b, locale: l) == "2 repos")
}

@Test func theApproximateMarkIsSpanish() {
    #expect(Copy.epicsFindingApproximately(mark: "nuevo", bundle: b, locale: l) == "nuevo aproximadamente")
}

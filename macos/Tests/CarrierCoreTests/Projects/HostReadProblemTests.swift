import Foundation
import Testing
@testable import CarrierCore

// Why a host's projects could not be read, as the kind the sheet draws a card for (docs/macos/projects.md): the mapping from what failed, and the words of each kind in both languages.

private func problem(_ error: Error) -> HostReadProblem { HostReadProblem.reading(error, bundle: english.bundle, locale: english.locale) }

@Test func aHostThatDoesNotAnswerIsNotReachableWhetherItRefusedOrTheConnectionFailed() {
    #expect(problem(ControlError.remote(.hostNotAnswering)).kind == .notAnswering)
    #expect(problem(ControlError.closed).kind == .notAnswering)
    #expect(problem(ControlError.timeout).kind == .notAnswering)
    #expect(problem(ControlError.remote(.hostNotAnswering)).text == Refusal.hostNotAnswering.shown(bundle: english.bundle, locale: english.locale))
}

@Test func anyOtherRefusalIsTheHostsOwnWords() {
    let said = problem(ControlError.remote(.words("The projects file is locked by another process")))
    #expect(said.kind == .refused && said.text == "The projects file is locked by another process")
    #expect(problem(ControlError.remote(.hostNotRunning)).kind == .refused)
}

@Test func aHostTheMenuSaysCannotBeReachedIsNotAnsweringWithTheMenusReason() {
    let read = HostReadProblem.unreachable(detail: "Cannot reach it · ws://10.0.0.7:7200")
    #expect(read.kind == .notAnswering && read.text == "Cannot reach it · ws://10.0.0.7:7200")
}

@MainActor @Test func theModelKeepsTheTypedProblemAndItsLongWordsAndClearsThemWhenTheHostAnswers() async {
    let host = CloneHost()
    let model = projectsModel(host, repo: { _ in nil })
    host.listFailure = ControlError.remote(.words("nope"))
    await model.refresh()
    #expect(model.hostReadProblem == HostReadProblem(kind: .refused, text: "nope") && model.hostProblem == "nope")
    host.listFailure = ControlError.closed
    await model.refresh()
    #expect(model.hostReadProblem?.kind == .notAnswering)
}

@Test func eachKindHasItsIconAndItsButton() {
    #expect(HostReadProblem(kind: .notAnswering, text: "").icon == .plug)
    #expect(HostReadProblem(kind: .refused, text: "").icon == .warning)
    // only a host that does not answer looks at its connection again before it is read again
    #expect(HostReadProblem(kind: .notAnswering, text: "").reconnects)
    #expect(HostReadProblem(kind: .refused, text: "").reconnects == false)
}

@Test func theCardSaysItsKindAndNamesTheHostInEnglish() {
    let (bundle, locale) = english
    let silent = HostReadProblem(kind: .notAnswering, text: "long")
    #expect(silent.title(bundle: bundle, locale: locale) == "Can't reach host")
    #expect(silent.line(host: "build-box", bundle: bundle, locale: locale) == "build-box didn't answer. Check that it is on and reachable, then try again.")
    #expect(silent.actionTitle(bundle: bundle, locale: locale) == "Reconnect")
    #expect(silent.actionLabel(host: "build-box", bundle: bundle, locale: locale) == "Reconnect build-box")

    let refused = HostReadProblem(kind: .refused, text: "The projects file is locked")
    #expect(refused.title(bundle: bundle, locale: locale) == "Couldn't read projects")
    // the host's own words, as they came
    #expect(refused.line(host: "build-box", bundle: bundle, locale: locale) == "The projects file is locked")
    #expect(refused.actionTitle(bundle: bundle, locale: locale) == "Try again")
}

@Test func theCardSaysItsKindAndNamesTheHostInSpanish() {
    let (bundle, locale) = spanish
    let silent = HostReadProblem(kind: .notAnswering, text: "long")
    #expect(silent.title(bundle: bundle, locale: locale) == "No se puede conectar con el host")
    #expect(silent.line(host: "build-box", bundle: bundle, locale: locale) == "build-box no respondió. Comprueba que esté encendido y accesible, y vuelve a intentar.")
    #expect(silent.actionTitle(bundle: bundle, locale: locale) == "Reconectar")
    #expect(silent.actionLabel(host: "build-box", bundle: bundle, locale: locale) == "Reconectar con build-box")

    let refused = HostReadProblem(kind: .refused, text: "El archivo está bloqueado")
    #expect(refused.title(bundle: bundle, locale: locale) == "No se pudieron leer los proyectos")
    #expect(refused.line(host: "build-box", bundle: bundle, locale: locale) == "El archivo está bloqueado")
}

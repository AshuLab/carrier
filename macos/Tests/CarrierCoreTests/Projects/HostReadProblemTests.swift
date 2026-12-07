import Foundation
import Testing
@testable import CarrierCore

// Why a host's projects could not be read, as the kind the sheet draws a card for (docs/macos/projects.md): the mapping from what failed, and the words of each kind in both languages.

private func problem(_ error: Error) -> HostReadProblem { HostReadProblem.reading(error, bundle: english.bundle, locale: english.locale) }

@Test func aHostThatLacksTheProjectReadsNeedsANewerCarrier() {
    for command in ["listProjects", "hostInfo"] {
        let read = problem(ControlError.remote(.hostLacks(command)))
        #expect(read.kind == .needsNewerHost, "\(command)")
        // the long message the other screens show is kept
        #expect(read.text == Refusal.projectsNeedNewerHost.shown(bundle: english.bundle, locale: english.locale), "\(command)")
    }
}

@Test func aHostThatDoesNotAnswerIsNotReachableWhetherItRefusedOrTheConnectionFailed() {
    #expect(problem(ControlError.remote(.hostNotAnswering)).kind == .notAnswering)
    #expect(problem(ControlError.closed).kind == .notAnswering)
    #expect(problem(ControlError.timeout).kind == .notAnswering)
    #expect(problem(ControlError.remote(.hostNotAnswering)).text == Refusal.hostNotAnswering.shown(bundle: english.bundle, locale: english.locale))
}

@Test func anyOtherRefusalIsTheHostsOwnWordsAndNotARestart() {
    let said = problem(ControlError.remote(.words("The projects file is locked by another process")))
    #expect(said.kind == .refused && said.text == "The projects file is locked by another process")
    // a command the host lacks that is not a project read is its own refusal, not an older host
    #expect(problem(ControlError.remote(.hostLacks("stopTask"))).kind == .refused)
    #expect(problem(ControlError.remote(.hostNotRunning)).kind == .refused)
}

@Test func aHostTheMenuSaysCannotBeReachedIsNotAnsweringWithTheMenusReason() {
    let read = HostReadProblem.unreachable(detail: "Cannot reach it · ws://10.0.0.7:7200")
    #expect(read.kind == .notAnswering && read.text == "Cannot reach it · ws://10.0.0.7:7200")
}

@MainActor @Test func theModelKeepsTheTypedProblemAndItsLongWordsAndClearsThemWhenTheHostAnswers() async {
    let host = CloneHost()
    let model = projectsModel(host, repo: { _ in nil })
    await model.refresh()
    #expect(model.hostReadProblem?.kind == .needsNewerHost && model.hostProblem == model.hostReadProblem?.text)
    host.listFailure = ControlError.remote(.words("nope"))
    await model.refresh()
    #expect(model.hostReadProblem == HostReadProblem(kind: .refused, text: "nope") && model.hostProblem == "nope")
    host.listFailure = ControlError.closed
    await model.refresh()
    #expect(model.hostReadProblem?.kind == .notAnswering)
}

@Test func eachKindHasItsIconAndItsButton() {
    #expect(HostReadProblem(kind: .needsNewerHost, text: "").icon == .arrowUp)
    #expect(HostReadProblem(kind: .notAnswering, text: "").icon == .plug)
    #expect(HostReadProblem(kind: .refused, text: "").icon == .warning)
    // only a host that does not answer looks at its connection again before it is read again
    #expect(HostReadProblem(kind: .notAnswering, text: "").reconnects)
    #expect(HostReadProblem(kind: .needsNewerHost, text: "").reconnects == false && HostReadProblem(kind: .refused, text: "").reconnects == false)
}

@Test func theCardSaysItsKindAndNamesTheHostInEnglish() {
    let (bundle, locale) = english
    let older = HostReadProblem(kind: .needsNewerHost, text: "long")
    #expect(older.title(bundle: bundle, locale: locale) == "Needs a newer Carrier")
    #expect(older.line(host: "Mac Studio", bundle: bundle, locale: locale) == "Mac Studio is running an older sessions service than this app. Restart it when no session is working, then try again.")
    #expect(older.actionTitle(bundle: bundle, locale: locale) == "Try again")
    #expect(older.actionLabel(host: "Mac Studio", bundle: bundle, locale: locale) == "Try again to read the projects of Mac Studio")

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
    let older = HostReadProblem(kind: .needsNewerHost, text: "long")
    #expect(older.title(bundle: bundle, locale: locale) == "Necesita una versión más nueva de Carrier")
    #expect(older.line(host: "Mac Studio", bundle: bundle, locale: locale) == "Mac Studio tiene un servicio de sesiones más viejo que esta app. Reinícialo cuando no haya sesiones trabajando y vuelve a intentar.")
    #expect(older.actionTitle(bundle: bundle, locale: locale) == "Reintentar")
    #expect(older.actionLabel(host: "Mac Studio", bundle: bundle, locale: locale) == "Reintentar leer los proyectos de Mac Studio")

    let silent = HostReadProblem(kind: .notAnswering, text: "long")
    #expect(silent.title(bundle: bundle, locale: locale) == "No se puede conectar con el host")
    #expect(silent.line(host: "build-box", bundle: bundle, locale: locale) == "build-box no respondió. Comprueba que esté encendido y accesible, y vuelve a intentar.")
    #expect(silent.actionTitle(bundle: bundle, locale: locale) == "Reconectar")
    #expect(silent.actionLabel(host: "build-box", bundle: bundle, locale: locale) == "Reconectar con build-box")

    let refused = HostReadProblem(kind: .refused, text: "El archivo está bloqueado")
    #expect(refused.title(bundle: bundle, locale: locale) == "No se pudieron leer los proyectos")
    #expect(refused.line(host: "build-box", bundle: bundle, locale: locale) == "El archivo está bloqueado")
}

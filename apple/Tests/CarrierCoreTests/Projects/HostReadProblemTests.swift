import Foundation
import Testing
@testable import CarrierCore

// Why a host's projects could not be read, as the kind the sheet draws a card for (docs/macos/projects.md): the mapping from what failed, and the words of each kind in both languages.

private func problem(_ error: Error) -> HostReadProblem { HostReadProblem.reading(error, bundle: english.bundle, locale: english.locale) }

@Test func aHostThatDoesNotAnswerIsNotReachableWhetherItRefusedOrTheConnectionFailed() {
    #expect(problem(ControlError.remote(.hostNotAnswering)).kind == .notAnswering)
    #expect(problem(ControlError.closed).kind == .notAnswering)
    #expect(problem(ControlError.timeout).kind == .notAnswering)
    #expect(problem(ControlError.unanswered) == HostReadProblem(kind: .notAnswering, text: Refusal.serverUnanswered.shown(bundle: english.bundle, locale: english.locale)))
    #expect(FilesProblem.reading(ControlError.unanswered, atRoot: false) == .hostDown)
    #expect(problem(ControlError.remote(.hostNotAnswering)).text == Refusal.hostNotAnswering.shown(bundle: english.bundle, locale: english.locale))
}

@Test func aHostTheMenuSaysCannotBeReachedIsNotAnsweringWithTheMenusReason() {
    let read = HostReadProblem.unreachable(detail: "Cannot reach it · ws://10.0.0.7:7200")
    #expect(read.kind == .notAnswering && read.text == "Cannot reach it · ws://10.0.0.7:7200")
}

@Test func eachKindHasItsIconAndItsButton() {
    #expect(HostReadProblem(kind: .notAnswering, text: "").icon == .plug)
    #expect(HostReadProblem(kind: .refused, text: "").icon == .warning)
    // only a host that does not answer looks at its connection again before it is read again
    #expect(HostReadProblem(kind: .notAnswering, text: "").reconnects)
    #expect(HostReadProblem(kind: .refused, text: "").reconnects == false)
}


@MainActor @Test func aReadWhoseScreenWentAwaySaysNothingOfTheHost() async {
    let host = CloneHost()
    host.failure = ControlError.closed
    let model = ProjectsModel(host: host, bundle: english.bundle, locale: english.locale, isLocal: { true }, name: { "Host" })
    let read = Task { await model.refresh() }
    read.cancel()
    await read.value
    #expect(model.hostReadProblem == nil)
    await model.refresh()
    #expect(model.hostReadProblem?.kind == .notAnswering, "one that was not cancelled is told")
}

import Foundation
import Testing
@testable import CarrierCore

/// Waits for the status to have its answer in.
@MainActor private func answered(_ status: ReloadStatus) async {
    for _ in 0..<15000 where status.pending { try? await Task.sleep(for: .milliseconds(2)) }
}

/// An engine that answers `answers` in order, each of them when its gate opens; records the order it was asked in.
private final class GatedEngine: @unchecked Sendable {
    private let lock = NSLock()
    private var asked = 0
    private var gates: [DispatchSemaphore]
    private let answers: [ReloadOutcome]

    init(answers: [ReloadOutcome], gated: Set<Int> = []) {
        self.answers = answers
        gates = answers.indices.map { _ in DispatchSemaphore(value: 0) }
        for index in answers.indices where !gated.contains(index) { gates[index].signal() }
    }

    var calls: Int { lock.withLock { asked } }
    func open(_ index: Int) { gates[index].signal() }

    var reload: Reload {
        {
            let mine = self.lock.withLock { () -> Int in self.asked += 1; return self.asked - 1 }
            self.gates[mine].wait()
            return self.answers[mine]
        }
    }
}

@MainActor @Test func aStoppedOrRestartedCarrierStartsWithoutTheAnswerOfTheOneBefore() async {
    let engine = GatedEngine(answers: [.refused(.words("x")), .applied], gated: [1])
    let status = ReloadStatus(reload: engine.reload)
    status.ask()
    await answered(status)
    #expect(status.isProblem && status.words(bundle: english.bundle, locale: english.locale) != nil)
    status.reset()
    #expect(status.outcome == nil && status.words(bundle: english.bundle, locale: english.locale) == nil && status.pending == false)
    // an ask that was on its way when it was reset does not bring its answer back
    status.ask()
    status.reset()
    engine.open(1)
    try? await Task.sleep(for: .milliseconds(40))
    #expect(status.outcome == nil)
}


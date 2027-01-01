import Foundation
import Testing

@testable import CarrierCore

/// The system's activity, written down: what was asked of it, in order.
@MainActor private final class FakeSystem: FleetActivitySystem {
    var onLoss: @MainActor (FleetActivityLoss) -> Void = { _ in }
    var asked: [String] = []
    var answer = FleetActivityStart.started

    func endLeftovers() { asked.append("end leftovers") }
    func start(_ activity: FleetActivity) -> FleetActivityStart {
        asked.append("start \(activity.content.lead.step)")
        return answer
    }
    func update(_ activity: FleetActivity) { asked.append("update \(activity.content.lead.step)") }
    func end() { asked.append("end") }
    func finish() { asked.append("finish") }

    /// What was asked since the last time.
    func news() -> [String] {
        defer { asked = [] }
        return asked
    }
}

@MainActor private final class Log {
    var lines: [String] = []
}

@MainActor @Suite struct FleetActivityKeeperTests {
    private let system = FakeSystem()
    private let log = Log()
    private let keeper: FleetActivityKeeper

    init() {
        let (system, log) = (system, log)
        keeper = FleetActivityKeeper(system: system, bundle: english.bundle, locale: english.locale, log: { line in MainActor.assumeIsolated { log.lines.append(line) } })
        #expect(system.news() == ["end leftovers"])
    }

    private func running(_ fields: [String: Any] = [:]) throws -> ConnectionState { .running(try fleetSnapshot([fleetEpic(fields)])) }

    @Test func itStartsWithTheFirstEpicFollowsItAndEndsAfterTheLast() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(try running(["slices": ["done": 1, "total": 5]]))
        keeper.hear(try running(["slices": ["done": 2, "total": 5]]))
        keeper.hear(try running(["stage": "review", "round": 1]))
        keeper.hear(try running(["stage": "review", "round": 2]))
        keeper.hear(.running(try fleetSnapshot([])))
        #expect(system.news() == ["start Build", "update Build 1/5", "update Build 2/5", "update Review 1", "update Review 2", "end"])
        keeper.hear(.running(try fleetSnapshot([])))
        #expect(system.news() == [])
    }

    @Test func nothingIsSentWhenWhatItShowsDidNotChange() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        _ = system.news()
        // the engine's news that the activity does not show
        keeper.hear(try running(["lastActivityAt": 99, "executionId": "other", "lastError": "x"]))
        keeper.windows(onScreen: true)
        #expect(system.news() == [])
    }

    @Test func aQueueWithNothingRunningShowsNothing() throws {
        keeper.windows(onScreen: true)
        keeper.hear(.running(try fleetSnapshot([], queue: [["repo": "acme/web", "issue": 1]])))
        #expect(system.news() == [])
    }

    @Test func withNoWindowOnScreenItWaitsForOne() throws {
        keeper.hear(try running())
        keeper.windows(onScreen: false)
        #expect(system.news() == [])
        keeper.hear(try running(["stage": "review", "round": 1]))
        keeper.windows(onScreen: true)
        #expect(system.news() == ["start Review 1"])
        // once started it needs none
        keeper.windows(onScreen: false)
        keeper.hear(try running(["stage": "fix", "round": 1]))
        keeper.hear(.running(try fleetSnapshot([])))
        #expect(system.news() == ["update Fixing", "end"])
        #expect(log.lines == [])
    }

    @Test func nothingStartsWhenTheWindowComesBackAfterTheLastEpic() throws {
        keeper.hear(try running())
        keeper.hear(.running(try fleetSnapshot([])))
        keeper.windows(onScreen: true)
        #expect(system.news() == [])
    }

    /// A window that the app counts and the system does not (in another space, say): no error, and the same news does not ask again.
    @Test func aRefusalForLackOfAWindowIsNoErrorAndTheWindowTriesAgain() throws {
        system.answer = .needsWindow
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
        #expect(log.lines == [])
        system.answer = .started
        keeper.windows(onScreen: true)
        #expect(system.news() == ["start Build"])
    }

    @Test func anotherRefusalIsLogged() throws {
        system.answer = .refused("not allowed")
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        #expect(log.lines == ["the Fleet activity did not start: not allowed"])
    }

    @Test func oneTheSystemEndsIsReplacedByTheRuleOfTheFirst() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        _ = system.news()
        system.onLoss(.ended)
        #expect(system.news() == ["start Build"])
        keeper.windows(onScreen: false)
        system.onLoss(.ended)
        #expect(system.news() == [])
        keeper.windows(onScreen: true)
        #expect(system.news() == ["start Build"])
    }

    @Test func oneThePersonTakesAwayStaysAwayUntilNothingIsUnderWay() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        _ = system.news()
        system.onLoss(.dismissed)
        keeper.hear(try running(["stage": "review", "round": 1]))
        keeper.windows(onScreen: true)
        #expect(system.news() == [])
        keeper.hear(.running(try fleetSnapshot([])))
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
    }

    @Test func fleetStoppingEndsIt() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build", "end"])
    }

    @Test func aQuitEndsItAndWaits() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.quit()
        #expect(system.news() == ["start Build", "end", "finish"])
    }
}

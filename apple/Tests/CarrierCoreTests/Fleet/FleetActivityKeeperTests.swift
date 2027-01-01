import Foundation
import Testing

@testable import CarrierCore

/// The system's activity, written down: what was asked of it, in order.
@MainActor private final class FakeSystem: FleetActivitySystem {
    var onLoss: @MainActor (FleetActivityLoss) -> Void = { _ in }
    var onAllowance: @MainActor (Bool) -> Void = { _ in }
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

/// Time that passes only when a test says so.
@MainActor private final class FakeTime {
    private(set) var now = Date(timeIntervalSince1970: 0)
    private var due: [(at: Date, work: @MainActor () -> Void)] = []

    func after(_ seconds: TimeInterval, _ work: @escaping @MainActor () -> Void) { due.append((now.addingTimeInterval(seconds), work)) }
    func pass(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        let ready = due.filter { $0.at <= now }
        due.removeAll { $0.at <= now }
        for timer in ready { timer.work() }
    }
}

@MainActor @Suite struct FleetActivityKeeperTests {
    private let time = FakeTime()
    private let system = FakeSystem()
    private let log = Log()
    private let keeper: FleetActivityKeeper

    init() {
        let (system, log, time) = (system, log, time)
        keeper = FleetActivityKeeper(
            system: system, now: { MainActor.assumeIsolated { time.now } }, bundle: english.bundle, locale: english.locale,
            log: { line in MainActor.assumeIsolated { log.lines.append(line) } }, after: { seconds, work in MainActor.assumeIsolated { time.after(seconds, work) } })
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

    @Test func theSwitchEndsItAtOnceAndBringsItBackWithWhatIsUnderWay() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.turn(on: true)
        #expect(system.news() == ["start Build"])
        keeper.turn(on: false)
        #expect(system.news() == ["end"])
        keeper.hear(try running(["stage": "review", "round": 1]))
        keeper.windows(onScreen: true)
        #expect(system.news() == [])
        keeper.turn(on: true)
        #expect(system.news() == ["start Review 1"])
    }

    @Test func turnedOnItWaitsForAWindowAndForAnEpic() throws {
        keeper.turn(on: false)
        keeper.hear(try running())
        keeper.turn(on: true)
        #expect(system.news() == [])
        keeper.windows(onScreen: true)
        #expect(system.news() == ["start Build"])
        keeper.turn(on: false)
        keeper.hear(.running(try fleetSnapshot([])))
        keeper.turn(on: true)
        #expect(system.news() == ["end"])
    }

    @Test func turnedOffAndOnItComesBackAfterADismissal() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        system.onLoss(.dismissed)
        keeper.turn(on: false)
        keeper.turn(on: true)
        #expect(system.news() == ["start Build", "start Build"])
    }

    @Test func turnedOffAndOnInABreakItWaitsForTheEngine() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        keeper.turn(on: false)
        keeper.turn(on: true)
        #expect(system.news() == ["start Build", "end"])
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
        // the grace of that break ends nothing
        time.pass(60)
        #expect(system.news() == [])
    }

    @Test func notAllowedByTheSystemItIsNotTriedAgainUntilItIsAndTheLogSaysItOnce() throws {
        system.answer = .notAllowed
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
        system.onAllowance(false)
        keeper.hear(try running(["stage": "review", "round": 1]))
        keeper.windows(onScreen: true)
        keeper.turn(on: false)
        keeper.turn(on: true)
        #expect(system.news() == [])
        #expect(log.lines == ["the Fleet activity is not shown: macOS does not allow Carrier's Live Activities"])
        system.answer = .started
        system.onAllowance(true)
        #expect(system.news() == ["start Review 1"])
        // the system may say the same twice
        system.onAllowance(true)
        #expect(system.news() == [])
    }

    /// The system takes away the one on show when the person stops allowing it, and may tell that as a dismissal, before or after it says so.
    @Test(arguments: [true, false], [FleetActivityLoss.ended, .dismissed])
    func takenAwayByTheSystemsSettingsItComesBackWhenAllowed(lossFirst: Bool, loss: FleetActivityLoss) throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        _ = system.news()
        system.answer = .notAllowed
        if lossFirst { system.onLoss(loss) }
        system.onAllowance(false)
        if lossFirst == false { system.onLoss(loss) }
        _ = system.news()
        keeper.hear(try running(["stage": "review", "round": 1]))
        #expect(system.news() == [])
        #expect(log.lines.count == 1)
        system.answer = .started
        system.onAllowance(true)
        #expect(system.news() == ["start Review 1"])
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

    @Test(arguments: [ConnectionState.stopped, .unreachable, .incompatible(update: nil)])
    func aBreakShorterThanTheGraceKeepsTheSameActivity(silence: ConnectionState) throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.windows(onScreen: false)
        keeper.hear(silence)
        time.pass(59)
        keeper.hear(silence)
        keeper.hear(try running())
        keeper.hear(try running(["stage": "review", "round": 1]))
        #expect(system.news() == ["start Build", "update Review 1"])
        // the timer of a break that is over ends nothing, and the next one has its whole grace
        keeper.hear(silence)
        time.pass(59)
        #expect(system.news() == [])
        time.pass(1)
        #expect(system.news() == ["end"])
    }

    @Test func aSilenceLongerThanTheGraceEndsItAndTheEngineComingBackStartsAnother() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        time.pass(30)
        // each failed try says so again: the grace counts from the first
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build"])
        time.pass(30)
        #expect(system.news() == ["end"])
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
    }

    @Test func nothingUnderWayAfterABreakEndsItAtOnce() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        keeper.hear(.running(try fleetSnapshot([])))
        #expect(system.news() == ["start Build", "end"])
        time.pass(60)
        #expect(system.news() == [])
    }

    @Test func oneTheSystemEndsInABreakWaitsForTheEngine() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        system.onLoss(.ended)
        keeper.windows(onScreen: true)
        #expect(system.news() == ["start Build"])
        keeper.hear(try running())
        #expect(system.news() == ["start Build"])
    }

    @Test func aDismissalSurvivesABreakBeforeItOrInIt() throws {
        keeper.windows(onScreen: true)
        for dismissedInTheBreak in [false, true] {
            keeper.hear(try running())
            if dismissedInTheBreak == false { system.onLoss(.dismissed) }
            keeper.hear(.stopped)
            if dismissedInTheBreak { system.onLoss(.dismissed) }
            time.pass(61)
            keeper.hear(try running())
            keeper.windows(onScreen: true)
            #expect(system.news() == ["start Build"])
            keeper.hear(.running(try fleetSnapshot([])))
            #expect(system.news() == [])
        }
    }

    @Test func aStopThePersonAskedForEndsItAtOnce() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.expectStop()
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build", "end"])
    }

    @Test func aStopThatWaitsForTheAgentsIsThePersonsUntilItHappensOrTheyTakeItBack() throws {
        let stopping = { ConnectionState.running(try fleetSnapshot([fleetEpic()], stopping: true)) }
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.expectStop()
        keeper.hear(try stopping())
        time.pass(3600)
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build", "end"])
        keeper.hear(try running())
        keeper.expectStop()
        keeper.hear(try stopping())
        keeper.expectRunning()
        keeper.hear(try running())
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build"])
    }

    @Test func aStopThatNeverHappenedDoesNotMakeALaterBreakAnEnd() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.expectStop()
        time.pass(31)
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build"])
    }

    @Test func aQuitEndsItAndWaits() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.quit()
        #expect(system.news() == ["start Build", "end", "finish"])
    }

    @Test func aQuitInABreakDoesNotWaitForTheGrace() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.stopped)
        keeper.quit()
        #expect(system.news() == ["start Build", "end", "finish"])
    }
}

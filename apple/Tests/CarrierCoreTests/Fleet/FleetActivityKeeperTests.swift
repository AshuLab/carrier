import Foundation
import Testing

@testable import CarrierCore

/// The system's activity, written down: what was asked of it, in order.
@MainActor private final class FakeSystem: FleetActivitySystem {
    var onLoss: @MainActor (FleetActivityLoss) -> Void = { _ in }
    var onAllowance: @MainActor (Bool) -> Void = { _ in }
    var asked: [String] = []
    var answer = FleetActivityStart.started
    /// The number of the last one started.
    private(set) var live = 0
    private var ended: Set<Int> = []

    func endLeftovers() { asked.append("end leftovers") }
    func start(_ activity: FleetActivity) -> FleetActivityStart {
        asked.append("start \(said(activity))")
        if answer == .started { live += 1 }
        return answer
    }
    func update(_ activity: FleetActivity, opens: Bool) { asked.append("\(opens ? "open" : "update") \(said(activity))") }
    private func said(_ activity: FleetActivity) -> String { activity.content.lead.step + (activity.content.several.map { " of \($0.count)" } ?? "") }
    func end() {
        asked.append("end")
        ended.insert(live)
    }
    /// The activity with this number is gone: the port keeps to itself one it was asked to end.
    func lose(_ number: Int, _ loss: FleetActivityLoss) { if ended.contains(number) == false { onLoss(loss) } }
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

/// Time that passes only when a test says so. Its timers count the time awake, as the worst of the system's do.
@MainActor private final class FakeTime {
    private(set) var now = Date(timeIntervalSince1970: 0)
    private var awake: TimeInterval = 0
    private var due: [(at: TimeInterval, work: @MainActor () -> Void)] = []

    func after(_ seconds: TimeInterval, _ work: @escaping @MainActor () -> Void) { due.append((awake + seconds, work)) }
    /// The Mac sleeps: the clock goes on and the timers stand still.
    func sleep(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
    func pass(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        awake += seconds
        let ready = due.filter { $0.at <= awake }
        due.removeAll { $0.at <= awake }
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
        // each change of the windows asks again, and the log says it again only when the answer is another
        keeper.windows(onScreen: true)
        system.answer = .refused("too many")
        keeper.windows(onScreen: true)
        keeper.windows(onScreen: true)
        #expect(log.lines == ["not allowed", "too many"].map { "the Fleet activity did not start: \($0)" })
    }

    /// The system tells the loss of the one it took away once another is on show.
    @Test func aLossToldAfterItIsAllowedAgainIsNotThePersonsDismissal() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        let old = system.live
        system.onAllowance(false)
        system.onAllowance(true)
        system.lose(old, .dismissed)
        keeper.hear(try running(["stage": "review", "round": 1]))
        #expect(system.news() == ["start Build", "end", "start Build", "update Review 1"])
    }

    @Test(arguments: [true, false]) func aStopNeitherStartsNorOpensItWithTheSwitchOffOrNotAllowed(byTheSwitch: Bool) throws {
        let set = { (on: Bool) in if byTheSwitch { keeper.turn(on: on) } else { system.onAllowance(on) } }
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        set(false)
        #expect(system.news() == ["start Build", "end"])
        keeper.hear(try stopped("timeout", at: 0))
        #expect(system.news() == [])
        // allowed again it is shown, and the stop is no longer news
        set(true)
        #expect(system.news() == ["start Failed"])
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

    /// The engine says once more that no agent is at work before it ends, so a silence with one at work is a break.
    @Test func aBreakWhileAStopWaitsForTheAgentsHasItsGrace() throws {
        let agent: [String: Any] = ["executionId": "e", "repo": "acme/tienda-web", "issue": 128, "stage": "ship", "harness": "claude", "model": "m", "startedAt": 0]
        func stopping(_ sessions: [[String: Any]]) throws -> ConnectionState { .running(try fleetSnapshot([fleetEpic()], stopping: true, sessions: sessions)) }
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.expectStop()
        keeper.hear(try stopping([agent]))
        keeper.hear(.unreachable)
        keeper.hear(.unreachable)
        time.pass(59)
        #expect(system.news() == ["start Build"])
        // back, and the stop is still the person's
        keeper.hear(try stopping([agent]))
        time.pass(60)
        keeper.hear(try stopping([]))
        #expect(system.news() == [])
        keeper.hear(.stopped)
        #expect(system.news() == ["end"])
        // pressed again while it waits, it is a stop now
        keeper.hear(try running())
        keeper.expectStop()
        keeper.hear(try stopping([agent]))
        keeper.expectStop()
        keeper.hear(try stopping([agent]))
        keeper.hear(.stopped)
        #expect(system.news() == ["start Build", "end"])
    }

    // MARK: the ones that stop

    private func stopped(_ kind: String, at: TimeInterval, _ fields: [String: Any] = [:]) throws -> ConnectionState { .running(try fleetSnapshot([stoppedEpic(kind, at: at, fields)])) }

    @Test(arguments: ["agent_needs_human", "timeout"]) func itOpensByItselfOnceForEachStop(kind: String) throws {
        let word = kind == "timeout" ? "Failed" : "Needs you"
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.windows(onScreen: false)
        keeper.hear(try stopped(kind, at: 0))
        #expect(system.news() == ["start Build", "open \(word)"])
        // other news of the same stop, and a break with the engine
        keeper.hear(try stopped(kind, at: 0, ["title": "Renamed"]))
        keeper.hear(.unreachable)
        keeper.hear(try stopped(kind, at: 0, ["title": "Renamed"]))
        #expect(system.news() == ["update \(word)"])
        // answered, it shows its step again, and its next stop is another
        keeper.hear(try running())
        keeper.hear(try stopped(kind, at: 5))
        #expect(system.news() == ["update Build", "open \(word)"])
    }

    @Test func itDoesNotOpenForAStopFromBeforeThisRunNorForOneThatGoesOnByItself() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try stopped("timeout", at: -60))
        keeper.hear(try stopped("timeout", at: -60, ["title": "Renamed"]))
        keeper.hear(try stopped("usage_limit", at: 0, ["resumeAt": 7_200_000]))
        #expect(system.news().filter { $0.hasPrefix("open") } == [])
    }

    @Test func aStopWithNoActivityYetStartsItAndOpensIt() throws {
        keeper.windows(onScreen: true)
        keeper.hear(.running(try fleetSnapshot([])))
        keeper.hear(try stopped("timeout", at: 0))
        #expect(system.news() == ["start Failed", "open Failed"])
    }

    @Test func aStopWhileItIsAwayIsNotOpenedLater() throws {
        keeper.hear(try running())
        keeper.hear(try stopped("timeout", at: 0))
        keeper.windows(onScreen: true)
        keeper.hear(try stopped("timeout", at: 0))
        #expect(system.news() == ["start Failed"])
    }

    @Test func aStopLeavesAfterItsHourWithNoNewsAndNoWindow() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.windows(onScreen: false)
        keeper.hear(.running(try fleetSnapshot([stoppedEpic("timeout"), fleetEpic(["issue": 3])])))
        _ = system.news()
        time.pass(3599)
        #expect(system.news() == [])
        time.pass(1)
        #expect(system.news() == ["update Build"])
    }

    @Test func readyEndsAfterFiveMinutesWithNoNews() throws {
        keeper.windows(onScreen: true)
        keeper.hear(.running(try fleetSnapshot([], done: [doneEpic(at: 0)])))
        time.pass(299)
        #expect(system.news() == ["start Ready"])
        time.pass(1)
        #expect(system.news() == ["end"])
        keeper.hear(.running(try fleetSnapshot([], done: [doneEpic(at: 0)])))
        #expect(system.news() == [])
    }

    @Test func anHourThatPassedWhileTheMacSleptEndsItWhenItWakes() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try stopped("timeout", at: 0))
        time.sleep(7200)
        #expect(system.news() == ["start Failed"])
        keeper.wake()
        #expect(system.news() == ["end"])
        // the engine's connection may be lost before the app hears that the Mac woke
        keeper.hear(try stopped("timeout", at: 7200))
        keeper.hear(.unreachable)
        time.sleep(7200)
        keeper.wake()
        #expect(system.news() == ["start Failed", "open Failed", "end"])
    }

    @Test func aSleepShorterThanTheHourDoesNotMakeItLonger() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try stopped("timeout", at: 0))
        time.pass(600)
        time.sleep(1800)
        keeper.wake()
        time.pass(1199)
        #expect(system.news() == ["start Failed"])
        time.pass(1)
        #expect(system.news() == ["end"])
    }

    @Test(arguments: [30.0, 600]) func aSleepDoesNotMakeTheGraceLonger(slept: TimeInterval) throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.unreachable)
        time.pass(20)
        time.sleep(slept)
        keeper.wake()
        #expect(system.news() == ["start Build"] + (slept > 40 ? ["end"] : []))
        time.pass(10)
        #expect(system.news() == (slept > 40 ? [] : ["end"]))
    }

    // MARK: a quota that waited

    @Test func aWaitThatBecomesThePersonsChoiceIsANewStopWithItsOwnHour() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(try stopped("usage_limit", at: 0, ["resumeAt": 18_000_000]))
        _ = system.news()
        time.pass(18_000)
        #expect(system.news() == ["update No quota"])
        keeper.hear(try stopped("usage_limit", at: 0))
        keeper.hear(try stopped("usage_limit", at: 0))
        #expect(system.news() == [])
        time.pass(45)
        #expect(system.news() == ["open Needs you"])
        time.pass(3554)
        #expect(system.news() == [])
        time.pass(1)
        #expect(system.news() == ["end"])
        // other news of it do not bring it back, and a wait that ends again is another stop
        keeper.hear(try stopped("usage_limit", at: 0))
        #expect(system.news() == [])
        keeper.hear(try stopped("usage_limit", at: 0, ["resumeAt": 90_000_000]))
        _ = system.news()
        keeper.hear(try stopped("usage_limit", at: 0))
        time.pass(45)
        #expect(system.news() == ["open Needs you"])
    }

    /// The engine takes the time of the wait away at once and runs the epic up to half a minute later.
    @Test func aWaitResumedByHandOpensNothing() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(try stopped("usage_limit", at: 0, ["resumeAt": 18_000_000]))
        _ = system.news()
        time.pass(600)
        keeper.hear(try stopped("usage_limit", at: 0))
        time.pass(30)
        keeper.hear(try stopped("usage_limit", at: 0))
        #expect(system.news() == [])
        keeper.hear(try running())
        #expect(system.news() == ["update Build"])
        time.pass(60)
        #expect(system.news() == [])
    }

    // MARK: several

    @Test func fromSeveralToOneAndBackItIsTheSameActivity() throws {
        time.pass(60)
        let other = fleetEpic(["issue": 9, "stage": "review", "round": 1])
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), other])))
        keeper.hear(try running())
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), other])))
        #expect(system.news() == ["start Build", "update Review 1 of 2", "update Build", "update Review 1 of 2"])
    }

    @Test(arguments: [30.0, 600]) func aBreakOfTheEngineKeepsTheOneThatLeads(silence: TimeInterval) throws {
        time.pass(60)
        func both(_ done: Int, known: Bool = true) throws -> ConnectionState {
            .running(try fleetSnapshot([fleetEpic(known ? ["slices": ["done": done, "total": 5]] : [:]), fleetEpic(["issue": 9, "stage": "review", "round": 1, "stageSince": 5000])]))
        }
        keeper.windows(onScreen: true)
        keeper.hear(try both(1))
        keeper.hear(try both(2))
        #expect(system.news() == ["start Review 1 of 2", "update Build 2/5 of 2"])
        keeper.hear(.unreachable)
        time.pass(silence)
        _ = system.news()
        keeper.hear(try both(0, known: false))
        keeper.hear(try both(2))
        #expect(system.news() == [silence > 60 ? "start Build of 2" : "update Build of 2", "update Build 2/5 of 2"])
    }

    @Test func aWaitThatBecomesAChoiceInABreakOfTheEngineIsSeenToo() throws {
        keeper.windows(onScreen: true)
        keeper.hear(try stopped("usage_limit", at: -18_000, ["resumeAt": 60_000]))
        _ = system.news()
        keeper.hear(.unreachable)
        time.pass(30)
        keeper.hear(try stopped("usage_limit", at: -18_000))
        time.pass(45)
        #expect(system.news() == ["open Needs you"])
    }

    // MARK: which stop opens it

    @Test func aStopBehindAnotherOpensItOnlyOnceItIsTheFirst() throws {
        let (asks, failed) = (stoppedEpic("review_limit", at: 0), stoppedEpic("timeout", at: 5, ["issue": 9]))
        keeper.windows(onScreen: true)
        keeper.hear(try running())
        keeper.hear(.running(try fleetSnapshot([asks])))
        _ = system.news()
        keeper.hear(.running(try fleetSnapshot([asks, failed])))
        #expect(system.news() == ["update Needs you of 2"])
        // the first one is answered
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), failed])))
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), failed])))
        #expect(system.news() == ["open Failed of 2"])
        // a newer question goes first and opens it, and the failure behind it was already said
        keeper.hear(.running(try fleetSnapshot([stoppedEpic("review_limit", at: 10), failed])))
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), failed])))
        #expect(system.news() == ["open Needs you of 2", "update Failed of 2"])
    }

    @Test func aStopBehindAnotherFromBeforeThisRunNeverOpensIt() throws {
        let (asks, failed) = (stoppedEpic("review_limit", at: -60), stoppedEpic("timeout", at: -50, ["issue": 9]))
        keeper.windows(onScreen: true)
        keeper.hear(.running(try fleetSnapshot([asks, failed])))
        keeper.hear(.running(try fleetSnapshot([fleetEpic(), failed])))
        #expect(system.news() == ["start Needs you of 2", "update Failed of 2"])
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

import AppKit
import CarrierCore
import Foundation
import Observation

/// What step 3 of the first-run flow shows: the six rows of `onboardingToolRows`, answered as each probe comes back and never all at once (git answers before the server does).
/// The agents are asked of This Mac's server (the Providers page's request), which is started in the background when it does not run; with it unavailable they say so, which is not "not
/// installed". It asks again on `refresh()` (the Check again button) and each time Carrier comes to the front, since the person installs and signs in somewhere else.
@MainActor @Observable final class OnboardingTools {
    /// The six rows, in `OnboardingToolID.allCases` order; every one is `.checking` until its probe answers.
    private(set) var rows: [OnboardingToolRow]
    /// A look is running; the rows keep their last answer meanwhile, so nothing flickers when Carrier comes to the front.
    private(set) var isChecking = false

    @ObservationIgnored private let probes: OnboardingToolProbes
    @ObservationIgnored private let includeAgents: Bool
    @ObservationIgnored private let log: (String) -> Void
    @ObservationIgnored private var facts = OnboardingToolFacts()
    /// The look that counts: one that is not the last has its answers dropped, since a newer one is on its way.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var look: Task<Void, Never>?
    @ObservationIgnored private var observer: NSObjectProtocol?

    init(
        probes: OnboardingToolProbes = SystemOnboardingToolProbes(), includeAgents: Bool = true,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        self.probes = probes
        self.includeAgents = includeAgents
        self.log = log
        rows = onboardingToolRows(facts)
    }

    /// Node.js, git and at least one agent ready.
    var canStartSession: Bool { onboardingCanStartSession(rows) }
    var agents: [OnboardingToolRow] { rows.filter { $0.id.isAgent } }
    var programs: [OnboardingToolRow] { rows.filter { $0.id.isAgent == false } }

    /// Whether it is watching for Carrier coming to the front.
    var isWatching: Bool { observer != nil }

    /// Looks now and each time Carrier comes to the front (`center` is the app's, and a test's own). Calling it again does not add a second watch.
    func start(center: NotificationCenter = .default) {
        if observer == nil {
            observer = center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        refresh()
    }

    /// Stops watching for Carrier coming to the front, and drops a look in progress.
    func stop(center: NotificationCenter = .default) {
        if let observer { center.removeObserver(observer) }
        observer = nil
        generation += 1
        look?.cancel()
        look = nil
        isChecking = false
    }

    /// Check again: asks every probe, and a look in progress is replaced.
    func refresh() {
        generation += 1
        let mine = generation
        look?.cancel()
        isChecking = true
        look = Task { await self.run(mine) }
    }

    /// `refresh` and wait until its answers are in.
    func refreshAndWait() async {
        refresh()
        await look?.value
    }

    private func run(_ mine: Int) async {
        await withTaskGroup(of: Void.self) { group in
            if includeAgents { group.addTask { await self.askAgents(mine) } }
            group.addTask {
                let node = await self.probes.node()
                await self.settle(mine) { $0.node = node }
            }
            group.addTask {
                let git = await self.probes.git()
                await self.settle(mine) { $0.git = git }
            }
            group.addTask {
                let gh = await self.probes.gh()
                await self.settle(mine) { $0.gh = gh }
            }
        }
        if mine == generation { isChecking = false }
    }

    private func askAgents(_ mine: Int) async {
        let started = await probes.startServer()
        guard mine == generation else { return }
        guard started else {
            log("onboarding: the sessions service did not start, so the agents are not known")
            return settle(mine) { $0.agents = .unavailable }
        }
        do {
            let reply = try await probes.providers()
            settle(mine) { $0.agents = .reply(reply) }
        } catch {
            // a server that is not there and one that answers badly are the same to the person: the agents are not known
            log("onboarding: could not read the agents from the sessions service: \(error)")
            settle(mine) { $0.agents = .unavailable }
        }
    }

    private func settle(_ mine: Int, _ change: (inout OnboardingToolFacts) -> Void) {
        guard mine == generation else { return }
        change(&facts)
        rows = onboardingToolRows(facts)
    }
}

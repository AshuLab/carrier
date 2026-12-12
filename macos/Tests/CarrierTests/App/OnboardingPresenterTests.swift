import CarrierCore
import Foundation
import Testing

@testable import Carrier

/// Probes that find nothing and are never waited for: the tests here look at whether the watch is on, not at what it finds.
private struct QuietProbes: OnboardingToolProbes {
    func startServer() async -> Bool { false }
    func providers() async throws -> HostProviders { throw ControlError.closed }
    func node() async -> OnboardingProgramAnswer { .missing }
    func git() async -> OnboardingProgramAnswer { .missing }
    func gh() async -> OnboardingProgramAnswer { .missing }
}

/// What the first-run flow does to the window and to the person's defaults.
@MainActor @Suite struct OnboardingPresenterTests {
    @MainActor private struct Rig {
        let shell = WindowShell()
        let defaults: UserDefaults
        let name = "OnboardingPresenterTests-\(UUID().uuidString)"

        init() { defaults = UserDefaults(suiteName: name)! }

        var started: Bool { AppPreferences(defaults: defaults).value(Preference.onboardingStarted) }
        var seen: Bool { AppPreferences(defaults: defaults).value(Preference.onboardingCompleted) }
        func presenter(_ launch: OnboardingLaunch, persists: Bool = true) -> OnboardingPresenter {
            OnboardingPresenter(shell: shell, launch: launch, preferences: AppPreferences(defaults: defaults), persists: persists, log: { _ in })
        }
        func watching(_ launch: OnboardingLaunch) -> OnboardingPresenter {
            OnboardingPresenter(
                shell: shell, launch: launch, preferences: AppPreferences(defaults: defaults), persists: false, tools: OnboardingTools(probes: QuietProbes(), log: { _ in }), log: { _ in })
        }
        func clean() { defaults.removePersistentDomain(forName: name) }
    }

    @Test func aFirstLaunchShowsItAndFinishingLandsOnNewSessionAndMarksItSeen() {
        let rig = Rig()
        defer { rig.clean() }
        var opened: [Selection] = []
        rig.shell.newSessionOpening = { opened.append($0) }
        let presenter = rig.presenter(.show)
        #expect(presenter.isShowing && rig.seen == false)
        presenter.finish(.finished)
        #expect(presenter.isShowing == false && rig.seen)
        #expect(rig.shell.selection == .newSession)
        // the same path as ⌘N: told the draft, with the place the window was at
        #expect(opened == [.newSession])
    }

    @Test func skippingOnTheFirstLaunchDoesTheSame() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.show)
        presenter.finish(.skipped)
        #expect(presenter.isShowing == false && rig.seen && rig.shell.selection == .newSession)
    }

    @Test func reopeningItAndFinishingLeavesTheSelectionWhereItWas() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.skip)
        #expect(presenter.isShowing == false)
        rig.shell.selection = .archive
        presenter.show()
        #expect(presenter.isShowing && rig.shell.selection == .archive)
        presenter.finish(.skipped)
        #expect(presenter.isShowing == false && rig.shell.selection == .archive)
    }

    @Test func reopeningItAfterTheFirstRunDoesNotLandOnNewSessionTheSecondTime() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.show)
        presenter.finish(.finished)
        rig.shell.selection = .terminals
        presenter.show()
        presenter.finish(.finished)
        #expect(rig.shell.selection == .terminals)
    }

    @Test func showingWhileItIsShownChangesNothing() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.show)
        presenter.show()
        presenter.finish(.finished)
        // still the first run: it was never reopened
        #expect(rig.shell.selection == .newSession)
    }

    @Test func anExistingInstallIsMarkedSeenAtOnceAndNothingShows() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.markSeen)
        #expect(presenter.isShowing == false && rig.seen)
    }

    @Test func showingItRemembersThatItStartedSoQuittingMidFlowShowsItAgain() throws {
        let name = "OnboardingPresenterTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        let setup = SetupStore(defaults: defaults)
        // first launch of a clean install: shown, started; then the launch saves its setup and the app quits
        #expect(OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: ["Carrier"], preferences: preferences, setup: setup).isShowing)
        #expect(preferences.value(Preference.onboardingStarted) && preferences.value(Preference.onboardingCompleted) == false)
        setup.save(SetupSettings())
        let again = OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: ["Carrier"], preferences: preferences, setup: setup)
        #expect(again.isShowing)
        again.finish(.finished)
        #expect(OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: ["Carrier"], preferences: preferences, setup: setup).isShowing == false)
    }

    @Test func anExistingInstallIsNotMarkedStartedAndAScriptedRunNeverIs() {
        let rig = Rig()
        defer { rig.clean() }
        _ = rig.presenter(.markSeen)
        #expect(rig.started == false)
        _ = rig.presenter(.show, persists: false)
        #expect(rig.started == false)
        _ = rig.presenter(.show)
        #expect(rig.started)
    }

    @Test func aSeenLaunchWritesNothing() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.skip)
        #expect(presenter.isShowing == false && rig.seen == false)
    }

    @Test func aScriptedRunWritesNothingEvenWhenItIsForcedAndFinished() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.show, persists: false)
        presenter.finish(.finished)
        #expect(presenter.isShowing == false && rig.seen == false)
    }

    @Test func finishingWhenItIsNotShownDoesNothing() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.skip)
        presenter.finish(.finished)
        #expect(rig.seen == false && rig.shell.selection == .newSession)
    }

    @Test func theLaunchReadsTheFlagsTheDefaultsAndTheSetupOfTheMachine() throws {
        func presenter(_ arguments: [String], completed: Bool = false, usedBefore: Bool = false) throws -> (OnboardingPresenter, UserDefaults, String) {
            let name = "OnboardingPresenterTests-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: name))
            let preferences = AppPreferences(defaults: defaults)
            if completed { preferences.store(true, for: Preference.onboardingCompleted) }
            let setup = SetupStore(defaults: defaults)
            if usedBefore { setup.save(SetupSettings()) }
            return (OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: arguments, preferences: preferences, setup: setup), defaults, name)
        }
        for (arguments, completed, usedBefore, shows) in [
            (["Carrier"], false, false, true), (["Carrier"], false, true, false), (["Carrier"], true, true, false),
            (["Carrier", "--fixture"], false, false, false), (["Carrier", "--fixture", "--selftest", "/tmp/x"], false, false, false), (["Carrier", "--smoke-window"], false, false, false),
            (["Carrier", "--fixture", "--onboarding"], true, true, true), (["Carrier", "--onboarding"], true, true, true),
        ] {
            let (made, defaults, name) = try presenter(arguments, completed: completed, usedBefore: usedBefore)
            defer { defaults.removePersistentDomain(forName: name) }
            #expect(made.isShowing == shows, "\(arguments) completed \(completed) used \(usedBefore)")
        }
    }

    @Test func anExistingInstallIsMarkedInTheDefaultsAtLaunchButAScriptedRunIsNot() throws {
        let name = "OnboardingPresenterTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let setup = SetupStore(defaults: defaults)
        setup.save(SetupSettings())
        _ = OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: ["Carrier", "--fixture"], preferences: AppPreferences(defaults: defaults), setup: setup)
        #expect(AppPreferences(defaults: defaults).value(Preference.onboardingCompleted) == false)
        _ = OnboardingPresenter.atLaunch(shell: WindowShell(), arguments: ["Carrier"], preferences: AppPreferences(defaults: defaults), setup: setup)
        #expect(AppPreferences(defaults: defaults).value(Preference.onboardingCompleted))
    }

    @Test func theProbesRunOnlyWhileTheFlowIsOnScreenInAnOpenWindow() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.watching(.show)
        // shown, but the window is not open yet
        #expect(presenter.tools.isWatching == false)
        presenter.windowDidOpen()
        #expect(presenter.tools.isWatching)
        // the red button: the flow stays up and the watch is off
        presenter.windowDidClose()
        #expect(presenter.isShowing && presenter.tools.isWatching == false)
        // opened again: the same flow, one watch
        presenter.windowDidOpen()
        presenter.windowDidOpen()
        #expect(presenter.isShowing && presenter.tools.isWatching)
        presenter.finish(.finished)
        #expect(presenter.tools.isWatching == false)
    }

    @Test func reopeningTheFlowAfterItEndedWatchesAgainAndAClosedWindowDoesNot() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.watching(.skip)
        presenter.windowDidOpen()
        #expect(presenter.tools.isWatching == false)
        presenter.show()
        #expect(presenter.tools.isWatching)
        presenter.finish(.skipped)
        #expect(presenter.tools.isWatching == false)
        // shown while the window is closed: nothing runs until it opens
        presenter.windowDidClose()
        presenter.show()
        #expect(presenter.isShowing && presenter.tools.isWatching == false)
        presenter.windowDidOpen()
        #expect(presenter.tools.isWatching)
    }

    @Test func closingTheWindowMidFlowKeepsItStartedAndForgetsNothing() {
        let rig = Rig()
        defer { rig.clean() }
        let presenter = rig.presenter(.show)
        presenter.windowDidOpen()
        presenter.windowDidClose()
        presenter.windowDidOpen()
        #expect(presenter.isShowing && rig.started && rig.seen == false)
        presenter.finish(.finished)
        // still the first run: the close and the reopening did not change where it lands
        #expect(rig.shell.selection == .newSession)
    }
}

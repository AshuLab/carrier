import CarrierCore
import Foundation
import Observation

/// Whether the first-run flow covers the whole window, instead of the sidebar and the page.
/// It opens by itself on a clean install until it is finished or skipped (`onboardingLaunch` decides), and again whenever the person asks (the menu, Settings > About): `show()`.
/// Finishing or skipping it marks it as seen; on the first launch it also lands the window on New session, and on a reopening it leaves the selection where it was.
@MainActor @Observable final class OnboardingPresenter {
    private(set) var isShowing: Bool
    /// What the agents step reads; the presenter owns it so the flow's probes live as long as the flow is on screen.
    let tools: OnboardingTools
    let choices: OnboardingChoices

    @ObservationIgnored private let shell: WindowShell
    @ObservationIgnored private let preferences: AppPreferences
    /// A scripted run (`--fixture`, `--selftest`, `--smoke-window`) writes nothing to the person's defaults.
    @ObservationIgnored private let persists: Bool
    @ObservationIgnored private let log: (String) -> Void
    /// The window is open on screen (it is closed with its red button and opened again from the Dock, the menu or a notification): the probes only run while it is, since a closed window has nobody to tell.
    @ObservationIgnored private var windowOpen = false
    /// The flow that opened by itself: finishing it is where the person starts working, so the window goes to New session.
    @ObservationIgnored private var firstRun: Bool

    init(
        shell: WindowShell, launch: OnboardingLaunch, preferences: AppPreferences = AppPreferences(), persists: Bool = true, tools: OnboardingTools? = nil, choices: OnboardingChoices? = nil,
        log: @escaping (String) -> Void = { FileHandle.standardError.write(Data("carrier: \($0)\n".utf8)) }
    ) {
        self.shell = shell
        self.preferences = preferences
        self.persists = persists
        self.tools = tools ?? OnboardingTools()
        self.choices = choices ?? OnboardingChoices(host: HostConnections.shared.thisMac.client.launching(config: .app))
        self.log = log
        isShowing = launch == .show
        firstRun = launch == .show
        // a clean install that quits before the end sees it again: its first launch already saved the setup that says Carrier ran
        if launch == .show, persists { preferences.store(true, for: Preference.onboardingStarted) }
        if launch == .markSeen, persists {
            preferences.store(true, for: Preference.onboardingCompleted)
            log("onboarding: this Mac has run Carrier before, so the first-run flow is marked as seen")
        }
    }

    /// The presenter of this launch, from the flags it was started with and what is in the defaults.
    /// Read before the first launch's setup detection saves anything (`onboardingUsedBefore`): the window controller is made before it runs.
    static func atLaunch(shell: WindowShell, arguments: [String] = CommandLine.arguments, preferences: AppPreferences = AppPreferences(), setup: SetupStore = SetupStore()) -> OnboardingPresenter {
        let scripted = ["--fixture", "--selftest", "--smoke-window"].contains { arguments.contains($0) }
        let launch = onboardingLaunch(
            completed: preferences.value(Preference.onboardingCompleted), started: preferences.value(Preference.onboardingStarted), usedBefore: onboardingUsedBefore(savedSetup: setup.load()),
            forced: arguments.contains("--onboarding"), scripted: scripted)
        return OnboardingPresenter(shell: shell, launch: launch, preferences: preferences, persists: scripted == false)
    }

    /// Opens it again, over whatever the window shows; a flow already on screen stays as it is.
    func show() {
        guard isShowing == false else { return }
        firstRun = false
        isShowing = true
        watchTools()
    }

    /// The window opened or came back from a close. A flow that was left on screen goes on where it was, since the window keeps its view.
    func windowDidOpen() {
        guard windowOpen == false else { return }
        windowOpen = true
        watchTools()
    }

    /// The window closed with the flow still on screen: it stays on, at the step it was, and the probes stop until the window opens again.
    func windowDidClose() {
        windowOpen = false
        watchTools()
    }

    /// The probes run while the flow is on screen in an open window, and not otherwise.
    private func watchTools() {
        if isShowing, windowOpen { tools.start() } else { tools.stop() }
    }

    /// The flow ended, by its last button or by Skip for now: it is marked as seen and the page comes back.
    func finish(_ exit: OnboardingExit) {
        guard isShowing else { return }
        if persists { preferences.store(true, for: Preference.onboardingCompleted) }
        // before the panel is drawn again and through the selection, as ⌘N does it, so the draft takes its host from the place the window was at
        if firstRun { shell.selection = .newSession }
        firstRun = false
        isShowing = false
        watchTools()
        log("onboarding: \(exit == .finished ? "finished" : "skipped")")
    }
}

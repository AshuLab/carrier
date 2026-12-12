import Foundation
import Testing
@testable import CarrierCore

@Test func theStepsGoFromWelcomeToDoneAndStopAtBothEnds() {
    #expect(OnboardingStep.allCases == [.welcome, .look, .tools, .permissions, .done])
    #expect(OnboardingStep.first == .welcome && OnboardingStep.last == .done)
    #expect(OnboardingStep.welcome.next == .look)
    #expect(OnboardingStep.permissions.next == .done)
    #expect(OnboardingStep.done.next == nil)
    #expect(OnboardingStep.welcome.previous == nil)
    #expect(OnboardingStep.done.previous == .permissions)
    for step in OnboardingStep.allCases { #expect(step.next?.previous == step || step == .done) }
}

@Test func aStepsPositionCountsFromOneOfFive() {
    #expect(OnboardingStep.allCases.map(\.position) == [1, 2, 3, 4, 5])
    #expect(OnboardingStep.count == 5)
    #expect(OnboardingStep.look.positionText(bundle: english.bundle, locale: english.locale) == "Step 2 of 5")
    #expect(OnboardingStep.look.positionText(bundle: spanish.bundle, locale: spanish.locale) == "Paso 2 de 5")
}

@Test func theProgressStartsOnTheWelcomeGoingForward() {
    let progress = OnboardingProgress()
    #expect(progress.step == .welcome && progress.direction == .forward)
}

@Test func theProgressRemembersWhichWayItMovedLast() {
    var progress = OnboardingProgress()
    #expect(progress.advance() && progress.step == .look && progress.direction == .forward)
    #expect(progress.advance() && progress.step == .tools)
    #expect(progress.goBack() && progress.step == .look && progress.direction == .back)
    #expect(progress.advance() && progress.direction == .forward)
}

@Test func theProgressStaysPutAtTheEnds() {
    var start = OnboardingProgress()
    #expect(start.goBack() == false)
    #expect(start == OnboardingProgress())

    var end = OnboardingProgress(step: .done, direction: .forward)
    #expect(end.advance() == false)
    #expect(end.step == .done && end.direction == .forward)

    var back = OnboardingProgress(step: .welcome, direction: .back)
    #expect(back.goBack() == false)
    #expect(back.direction == .back)
}

@Test func whatIsMissingIsNodeThenGitThenAnAgent() {
    #expect(onboardingMissing(nodeReady: true, gitReady: true, agentReady: true).isEmpty)
    #expect(onboardingMissing(nodeReady: true, gitReady: false, agentReady: true) == [.git])
    #expect(onboardingMissing(nodeReady: true, gitReady: true, agentReady: false) == [.agent])
    #expect(onboardingMissing(nodeReady: true, gitReady: false, agentReady: false) == [.git, .agent])
    #expect(onboardingMissing(nodeReady: false, gitReady: true, agentReady: true) == [.node])
    #expect(onboardingMissing(nodeReady: false, gitReady: false, agentReady: false) == [.node, .git, .agent])
}

@Test func theLastStepSaysAllSetOrAlmostThere() {
    func title(_ missing: [OnboardingMissing], _ language: (bundle: Bundle, locale: Locale)) -> String {
        onboardingDoneTitle(missing: missing, bundle: language.bundle, locale: language.locale)
    }
    func lead(_ missing: [OnboardingMissing], _ language: (bundle: Bundle, locale: Locale)) -> String {
        onboardingDoneLead(missing: missing, bundle: language.bundle, locale: language.locale)
    }
    #expect(title([], english) == "You're all set")
    #expect(lead([], english) == "Here is how it fits together.")
    #expect(title([.git], english) == "Almost there")
    #expect(lead([.git], english) == "Install git to start a session. Reopen this guide from the menu.")
    #expect(lead([.agent], english) == "Install an agent to start a session. Reopen this guide from the menu.")
    #expect(lead([.git, .agent], english) == "Install git and an agent to start a session. Reopen this guide from the menu.")
    #expect(lead([.node], english) == "Install Node.js 22 or newer to start a session. Reopen this guide from the menu.")
    #expect(lead([.node, .git, .agent], english) == "Install Node.js 22 or newer, git, and an agent to start a session. Reopen this guide from the menu.")

    #expect(title([], spanish) == "Todo listo")
    #expect(title([.agent], spanish) == "Casi listo")
    #expect(lead([.git, .agent], spanish) == "Instala git y un agente para iniciar una sesión. Vuelve a abrir esta guía desde el menú.")
    #expect(lead([.node, .git, .agent], spanish) == "Instala Node.js 22 o posterior, git y un agente para iniciar una sesión. Vuelve a abrir esta guía desde el menú.")
}

@Test func theOnboardingPreferenceIsOffUntilTheFlowEnds() {
    #expect(Preference.onboardingCompleted.name == "onboarding.completed")
    #expect(Preference.onboardingCompleted.defaultValue == false)
    #expect(Preference.defaultValues["onboarding.completed"] == AnyHashable(false))
}

@Test func theMenuItemAndTheNewPermissionRowsReadInBothLanguages() {
    #expect(Copy.menuItem(which: .welcome, bundle: english.bundle, locale: english.locale) == "Welcome to Carrier…")
    #expect(Copy.menuItem(which: .welcome, bundle: spanish.bundle, locale: spanish.locale) == "Bienvenido a Carrier…")
    #expect(Copy.permissionsFullDiskAccess(bundle: english.bundle, locale: english.locale) == "Full Disk Access")
    #expect(Copy.permissionsScreenRecording(bundle: english.bundle, locale: english.locale) == "Screen & System Audio Recording")
    #expect(Copy.permissionsFullDiskAccess(bundle: spanish.bundle, locale: spanish.locale) == "Acceso total al disco")
}

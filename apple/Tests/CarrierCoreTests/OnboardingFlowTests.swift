import Foundation
import Testing
@testable import CarrierCore

@Test func theStepsGoFromWelcomeToThePermissionsAndStopAtBothEnds() {
    #expect(OnboardingStep.allCases == [.welcome, .agents, .access, .look, .permissions])
    #expect(OnboardingStep.first == .welcome && OnboardingStep.last == .permissions)
    #expect(OnboardingStep.welcome.next == .agents)
    #expect(OnboardingStep.agents.next == .access)
    #expect(OnboardingStep.permissions.next == nil)
    #expect(OnboardingStep.welcome.previous == nil)
    #expect(OnboardingStep.permissions.previous == .look)
    for step in OnboardingStep.allCases { #expect(step.next?.previous == step || step == .permissions) }
}

@Test func aStepsPositionCountsFromOneOfFive() {
    #expect(OnboardingStep.allCases.map(\.position) == [1, 2, 3, 4, 5])
    #expect(OnboardingStep.count == 5)
    #expect(OnboardingStep.agents.positionText(bundle: english.bundle, locale: english.locale) == "Step 2 of 5")
    #expect(OnboardingStep.agents.positionText(bundle: spanish.bundle, locale: spanish.locale) == "Paso 2 de 5")
}

@Test func theProgressRemembersWhichWayItMovedLast() {
    var progress = OnboardingProgress()
    #expect(progress.advance() && progress.step == .agents && progress.direction == .forward)
    #expect(progress.advance() && progress.step == .access)
    #expect(progress.goBack() && progress.step == .agents && progress.direction == .back)
    #expect(progress.advance() && progress.direction == .forward)
}

@Test func theProgressStaysPutAtTheEnds() {
    var start = OnboardingProgress()
    #expect(start.goBack() == false)
    #expect(start == OnboardingProgress())

    var end = OnboardingProgress(step: .permissions, direction: .forward)
    #expect(end.advance() == false)
    #expect(end.step == .permissions && end.direction == .forward)

    var back = OnboardingProgress(step: .welcome, direction: .back)
    #expect(back.goBack() == false)
    #expect(back.direction == .back)
}

@Test func theMenuItemAndTheNewPermissionRowsReadInBothLanguages() {
    #expect(Copy.menuItem(which: .welcome, bundle: english.bundle, locale: english.locale) == "Welcome to Carrier…")
    #expect(Copy.menuItem(which: .welcome, bundle: spanish.bundle, locale: spanish.locale) == "Bienvenido a Carrier…")
    #expect(Copy.permissionsFullDiskAccess(bundle: english.bundle, locale: english.locale) == "Full Disk Access")
    #expect(Copy.permissionsScreenRecording(bundle: english.bundle, locale: english.locale) == "Screen & System Audio Recording")
    #expect(Copy.permissionsFullDiskAccess(bundle: spanish.bundle, locale: spanish.locale) == "Acceso total al disco")
}

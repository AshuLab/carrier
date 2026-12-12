import Foundation
import Testing

@testable import CarrierCore

@Suite struct OnboardingPermissionOfferTests {
    @Test func theMicrophoneAsksTheFirstTimeAndThenSendsThePersonToSystemSettings() {
        #expect(onboardingOffer(microphone: .notAsked) == .ask)
        #expect(onboardingOffer(microphone: .denied) == .openSettings)
        #expect(onboardingOffer(microphone: .allowed) == .allowed)
    }

    @Test func accessibilityIsAllowedOrOpensSystemSettings() {
        #expect(onboardingOffer(accessibilityTrusted: true) == .allowed)
        #expect(onboardingOffer(accessibilityTrusted: false) == .openSettings)
    }

    @Test func notificationsWaitForMacOSAndAskTheFirstTime() {
        #expect(onboardingOffer(notifications: nil) == .checking)
        #expect(onboardingOffer(notifications: .notAsked) == .ask)
        #expect(onboardingOffer(notifications: .denied) == .openSettings)
        #expect(onboardingOffer(notifications: .noBundle) == .nothing)
        #expect(onboardingOffer(notifications: .allowed(NotificationDelivery(style: .banners, soundOn: true))) == .allowed)
    }

    @Test func theAgentsPermissionsShowTheButtonUntilTheyAreKnownToBeAllowed() {
        #expect(onboardingOffer(agent: .allowed) == .allowed)
        #expect(onboardingOffer(agent: .notAllowed) == .openSettings)
        #expect(onboardingOffer(agent: .unknown) == .openSettings)
    }
}

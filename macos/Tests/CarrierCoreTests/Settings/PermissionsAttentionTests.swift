import Foundation
import Testing
@testable import CarrierCore

// What the Permissions page and its badge count: only a permission that is in the way of something the person turned on.

private let delivery = NotificationDelivery(style: .banners, soundOn: true)

@Test func everythingInTheWayIsListedInTheOrderOfThePage() {
    #expect(permissionsNeedingAttention(microphone: .denied, dictationOn: true, accessibilityTrusted: false, globalDictationOn: true, notifications: .denied) == [.microphone, .accessibility, .notifications])
}

@Test func theTwoPermissionsForTheAgentsAreAChipOrNothingAndNeverAnAttention() {
    #expect(AgentPermission.allowed.answer == .allowed)
    #expect(AgentPermission.notAllowed.answer == .notAllowed)
    // a probe that could not tell is no chip, not a guess
    #expect(AgentPermission.unknown.answer == nil)
    #expect(PermissionKind.allCases.count == 3)
}


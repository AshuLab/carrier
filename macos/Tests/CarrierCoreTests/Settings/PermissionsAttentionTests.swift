import Foundation
import Testing
@testable import CarrierCore

// What the Permissions page and its badge count: only a permission that is in the way of something the person turned on.

private let delivery = NotificationDelivery(style: .banners, soundOn: true)

@Test func nothingIsInTheWayWhenEverythingIsAllowed() {
    #expect(permissionsNeedingAttention(microphone: .allowed, dictationOn: true, accessibilityTrusted: true, globalDictationOn: true, notifications: .allowed(delivery)).isEmpty)
}

@Test func aBlockedMicrophoneMattersOnlyWhileDictationIsOn() {
    #expect(permissionsNeedingAttention(microphone: .denied, dictationOn: true, accessibilityTrusted: true, globalDictationOn: false, notifications: .allowed(delivery)) == [.microphone])
    #expect(permissionsNeedingAttention(microphone: .denied, dictationOn: false, accessibilityTrusted: true, globalDictationOn: false, notifications: .allowed(delivery)).isEmpty)
}

@Test func accessibilityMattersOnlyWhileDictateInAnyAppIsOn() {
    #expect(permissionsNeedingAttention(microphone: .allowed, dictationOn: true, accessibilityTrusted: false, globalDictationOn: true, notifications: nil) == [.accessibility])
    // without Dictate in any app the text is pasted in Carrier's own box, which needs no Accessibility
    #expect(permissionsNeedingAttention(microphone: .allowed, dictationOn: true, accessibilityTrusted: false, globalDictationOn: false, notifications: nil).isEmpty)
    #expect(permissionsNeedingAttention(microphone: .allowed, dictationOn: false, accessibilityTrusted: false, globalDictationOn: true, notifications: nil).isEmpty)
}

@Test func deniedNotificationsAlwaysMatterButNotAskedYetOrNoBundleDoNot() {
    func found(_ notifications: NotificationPermission?) -> [PermissionKind] {
        permissionsNeedingAttention(microphone: .allowed, dictationOn: false, accessibilityTrusted: true, globalDictationOn: false, notifications: notifications)
    }
    #expect(found(.denied) == [.notifications])
    // the first notification asks; a build outside Carrier.app cannot; and macOS may not have answered yet
    #expect(found(.notAsked).isEmpty && found(.noBundle).isEmpty && found(nil).isEmpty)
}

@Test func everythingInTheWayIsListedInTheOrderOfThePage() {
    #expect(permissionsNeedingAttention(microphone: .denied, dictationOn: true, accessibilityTrusted: false, globalDictationOn: true, notifications: .denied) == [.microphone, .accessibility, .notifications])
}

@Test func thePermissionsPageHasItsOwnTitleInBothLanguagesAndIsRememberedByItsIdentifier() {
    #expect(SettingsPage.permissions.title(bundle: english.bundle, locale: english.locale) == "Permissions")
    #expect(SettingsPage.permissions.title(bundle: spanish.bundle, locale: spanish.locale) == "Permisos")
    #expect(SettingsPage(stored: "permissions") == .permissions)
}

@Test func theTwoPermissionsForTheAgentsAreAChipOrNothingAndNeverAnAttention() {
    #expect(AgentPermission.allowed.answer == .allowed)
    #expect(AgentPermission.notAllowed.answer == .notAllowed)
    // a probe that could not tell is no chip, not a guess
    #expect(AgentPermission.unknown.answer == nil)
    #expect(PermissionKind.allCases.count == 3)
}

@Test func theAgentRowsAreSearchableOnThePermissionsAndAboutPages() {
    let rows = settingsIndex.filter { $0.page == .permissions }.map(\.rowID)
    #expect(rows.contains("full-disk-access") && rows.contains("screen-recording"))
    #expect(settingsIndex.contains { $0.page == .about && $0.rowID == "welcome" })
}

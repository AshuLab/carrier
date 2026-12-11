import Foundation
import Testing
@testable import CarrierCore

// The person's side of notifications: the switches, the quiet hours, the reminder interval, what macOS says about the permission and when a banner shows.
// What is detected is in NotificationSources, what is decided and counted in NotificationHubTests.

@Test func theSoundIsOnUntilTurnedOff() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    #expect(AppPreferences(defaults: defaults).notifiesWithSound)
    defaults.set(false, forKey: Preference.notifySound.name)
    #expect(AppPreferences(defaults: defaults).notifiesWithSound == false)
}

// quiet hours

private func at(_ hour: Int, _ minute: Int = 0) -> Date {
    Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date(timeIntervalSince1970: 1_800_000_000))!
}

@Test func quietHoursAreOffUntilTurnedOnAndOfferTenPMToEightAM() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    #expect(AppPreferences(defaults: defaults).quietHours == QuietHours(enabled: false, start: 22 * 60, end: 8 * 60))
    #expect(AppPreferences(defaults: defaults).quietHours.contains(at(23)) == false)
    defaults.set(true, forKey: Preference.notifyQuiet.name)
    defaults.set(9 * 60 + 30, forKey: Preference.notifyQuietStart.name)
    #expect(AppPreferences(defaults: defaults).quietHours == QuietHours(enabled: true, start: 9 * 60 + 30, end: 8 * 60))
}

@Test func aWindowInsideOneDayIsQuietFromItsStartUntilItsEnd() {
    let hours = QuietHours(enabled: true, start: 13 * 60, end: 15 * 60)
    #expect(hours.contains(at(12, 59)) == false)
    #expect(hours.contains(at(13)))
    #expect(hours.contains(at(14, 59)))
    #expect(hours.contains(at(15)) == false)
}

@Test func aWindowThatCrossesMidnightIsQuietOnBothSidesOfIt() {
    let hours = QuietHours(enabled: true, start: 22 * 60, end: 8 * 60)
    #expect(hours.contains(at(21, 59)) == false)
    #expect(hours.contains(at(22)))
    #expect(hours.contains(at(23, 30)))
    #expect(hours.contains(at(0)))
    #expect(hours.contains(at(7, 59)))
    #expect(hours.contains(at(8)) == false)
    #expect(hours.contains(at(12)) == false)
}

@Test func aWindowWithEqualStartAndEndIsNeverQuiet_AndOffIsNeverQuiet() {
    let same = QuietHours(enabled: true, start: 6 * 60, end: 6 * 60)
    #expect([0, 6, 12, 23].allSatisfy { same.contains(at($0)) == false })
    #expect(QuietHours(enabled: false, start: 22 * 60, end: 8 * 60).contains(at(23)) == false)
}

@Test func theSwitchesAreOnUntilTurnedOff() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let policy = NotificationPolicy.preferences { AppPreferences(defaults: defaults) }
    #expect(NotificationKind.allCases.allSatisfy(policy.isEnabled))
    defaults.set(false, forKey: Preference.notifyReadyForTest.name)
    #expect(policy.isEnabled(.epicReady) == false && policy.isEnabled(.epicNeedsYou))
    defaults.set(false, forKey: Preference.notifyNeedsYou.name)
    #expect(policy.isEnabled(.epicReady) == false && policy.isEnabled(.epicNeedsYou) == false && policy.isEnabled(.problem))
}

@Test func aProblemAndNotInFrontAreOnUntilTurnedOff() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    let policy = NotificationPolicy.preferences { AppPreferences(defaults: defaults) }
    #expect(policy.isEnabled(.problem) && AppPreferences(defaults: defaults).notifiesOnlyWhenAway)
    defaults.set(false, forKey: Preference.notifyProblem.name)
    defaults.set(false, forKey: Preference.notifyOnlyWhenAway.name)
    #expect(policy.isEnabled(.problem) == false && AppPreferences(defaults: defaults).notifiesOnlyWhenAway == false)
}

@Test func aBannerIsHeldBackOnlyWhenAskedAndTheAppIsInFront_AndTheTestAlwaysShows() {
    #expect(shouldPresent(onlyWhenAway: true, appIsActive: true, isTest: false) == false)
    #expect(shouldPresent(onlyWhenAway: true, appIsActive: false, isTest: false))
    #expect(shouldPresent(onlyWhenAway: false, appIsActive: true, isTest: false))
    #expect(shouldPresent(onlyWhenAway: true, appIsActive: true, isTest: true))
    // a notice marked always shows with the app in front too, as the keep awake's end does
    #expect(shouldPresent(onlyWhenAway: true, appIsActive: true, isTest: false, always: true))
    #expect(AppNotification(.chatDone, title: "t", body: "b").always == false && AppNotification(.keepAwakeEnded, title: "t", body: "b").always)
}

// problems

private struct StubCentre: NotificationPermissionReader {
    var answer: SystemNotificationAnswer
    func read(_ done: @escaping (SystemNotificationAnswer) -> Void) { done(answer) }
}

private struct UntouchableCentre: NotificationPermissionReader {
    func read(_ done: @escaping (SystemNotificationAnswer) -> Void) { Issue.record("the centre was read without a bundle") }
}

private let banners = NotificationDelivery(style: .banners, soundOn: true)

@Test func theSystemsThreeAnswersAndAMissingBundleAreTheFourStates() {
    func permission(_ answer: SystemNotificationAnswer) -> NotificationPermission? {
        var shown: NotificationPermission?
        readPermission(bundleIdentifier: "dev.ashulab.carrier", reader: StubCentre(answer: answer)) { shown = $0 }
        return shown
    }
    #expect(permission(.allowed(banners)) == .allowed(banners))
    #expect(permission(.denied) == .denied)
    #expect(permission(.notAsked) == .notAsked)

    var noBundle: NotificationPermission?
    readPermission(bundleIdentifier: nil, reader: UntouchableCentre()) { noBundle = $0 }
    #expect(noBundle == .noBundle)
}

@Test func thePermissionSaysWhatMacOSReallyDoes() {
    let e = (bundle: english.bundle, locale: english.locale)
    // how macOS shows the notifications is its own line; whether they are allowed is said as every other permission says it
    #expect(NotificationPermission.allowed(banners).deliveryText(bundle: e.bundle, locale: e.locale) == "Banners · sound on")
    #expect(NotificationPermission.allowed(.init(style: .alerts, soundOn: false)).deliveryText(bundle: e.bundle, locale: e.locale) == "Alerts · sound off")
    #expect(NotificationPermission.allowed(.init(style: .none, soundOn: true)).deliveryText(bundle: e.bundle, locale: e.locale) == "Notifications are set to None in System Settings, so nothing shows")
    #expect(NotificationPermission.allowed(.init(style: .none, soundOn: true)).showsNothing && NotificationPermission.allowed(banners).showsNothing == false)
    #expect(NotificationPermission.denied.deliveryText() == nil && NotificationPermission.notAsked.deliveryText() == nil && NotificationPermission.noBundle.deliveryText() == nil)
    #expect([NotificationPermission.allowed(banners), .denied, .notAsked, .noBundle].map(\.answer) == [.allowed, .notAllowed, .notAsked, .unavailable])
}

@Test func everyPermissionIsAnsweredInTheSameWordsWhateverMacOSCallsIt() {
    let e = (bundle: english.bundle, locale: english.locale), s = (bundle: spanish.bundle, locale: spanish.locale)
    #expect([PermissionAnswer.allowed, .notAllowed, .notAsked, .unavailable].map { $0.text(bundle: e.bundle, locale: e.locale) } == ["Allowed", "Not allowed", "Not asked yet", "Only available from Carrier.app"])
    #expect([PermissionAnswer.allowed, .notAllowed, .notAsked].map { $0.text(bundle: s.bundle, locale: s.locale) } == ["Permitido", "No permitido", "Aún no se pide"])
    // the microphone and Accessibility answer as the notifications do
    #expect([MicrophonePermission.allowed, .denied, .notAsked].map(\.answer) == [.allowed, .notAllowed, .notAsked])
    #expect(PermissionAnswer(accessibilityTrusted: true) == .allowed && PermissionAnswer(accessibilityTrusted: false) == .notAllowed)
}

@Test func aTestThatMacOSWouldSwallowSaysWhy() {
    #expect(NotificationPermission.denied.testAdvice(bundle: english.bundle, locale: english.locale) == "Notifications are off for Carrier in System Settings.")
    #expect(NotificationPermission.allowed(.init(style: .none, soundOn: false)).testAdvice(bundle: english.bundle, locale: english.locale) != nil)
    #expect(NotificationPermission.allowed(banners).testAdvice(bundle: english.bundle, locale: english.locale) == nil)
    #expect(NotificationPermission.notAsked.testAdvice(bundle: english.bundle, locale: english.locale) == nil)
}

// the chat sessions

@Test func theDockBadgeIsOnUntilTurnedOff() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    #expect(AppPreferences(defaults: defaults).showsDockBadge)
    defaults.set(false, forKey: Preference.notifyDockBadge.name)
    #expect(AppPreferences(defaults: defaults).showsDockBadge == false)
}

private let start = Date(timeIntervalSince1970: 1_000_000)
private func after(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }

@Test func aReminderIsDueOnceTheIntervalHasPassedSinceTheLastNotification() {
    let last = ["epic a/b#1": start]
    #expect(remindersDue(needing: ["epic a/b#1"], lastNotified: last, every: .quarterHour, now: after(14)).isEmpty)
    #expect(remindersDue(needing: ["epic a/b#1"], lastNotified: last, every: .quarterHour, now: after(15)) == ["epic a/b#1"])
    #expect(remindersDue(needing: ["epic a/b#1"], lastNotified: last, every: .hour, now: after(59)).isEmpty)
    #expect(remindersDue(needing: ["epic a/b#1"], lastNotified: last, every: .hour, now: after(60)) == ["epic a/b#1"])
}

@Test func neverRemindsNothing() {
    #expect(remindersDue(needing: ["a"], lastNotified: ["a": start], every: .never, now: after(10_000)).isEmpty)
}

@Test func anItemThatStoppedNeedingAttentionIsNotDueAndOneWithoutAHistoryYetIsNotEither() {
    let last = ["a": start, "b": start]
    #expect(remindersDue(needing: ["a", "c"], lastNotified: last, every: .quarterHour, now: after(20)) == ["a"])
}

@Test func theReminderIntervalIsNeverUntilChosenAndABadValueReadsAsNever() {
    let defaults = UserDefaults(suiteName: "carrier-test-\(UUID().uuidString)")!
    #expect(AppPreferences(defaults: defaults).reminderInterval == .never)
    defaults.set(900, forKey: Preference.notifyReminder.name)
    #expect(AppPreferences(defaults: defaults).reminderInterval == .quarterHour)
    defaults.set(3600, forKey: Preference.notifyReminder.name)
    #expect(AppPreferences(defaults: defaults).reminderInterval == .hour)
    defaults.set(7, forKey: Preference.notifyReminder.name)
    #expect(AppPreferences(defaults: defaults).reminderInterval == .never)
}

@Test func theTestNotificationOfSettingsSaysItsWordsInBothLanguages() {
    let inSpanish = testNotification(sound: true, quiet: false, bundle: spanish.bundle, locale: spanish.locale)
    #expect(inSpanish == AppNotification(.test, title: "Prueba de Carrier", body: "Las notificaciones funcionan", sound: true, quiet: false))
    let inEnglish = testNotification(sound: false, quiet: true, bundle: english.bundle, locale: english.locale)
    #expect(inEnglish == AppNotification(.test, title: "Carrier test", body: "Notifications are working", sound: false, quiet: true))
}


import Foundation
import Testing
@testable import CarrierCore

// The table of kinds in docs/macos/notifications.md, as facts.

@Test func eachKindSaysWhetherItRemindsShowsInFrontAndPlaysASound() {
    #expect(NotificationKind.allCases.filter(\.reminds) == [.epicNeedsYou, .chatNeedsAttention])
    #expect(NotificationKind.allCases.filter(\.showsInFront) == [.keepAwakeEnded, .test])
    #expect(NotificationKind.allCases.filter { $0.playsSound == false } == [.keepAwakeEnded])
}

@Test func aNotificationKnowsWhatItOpens() {
    #expect(AppNotification(.epicNeedsYou, title: "t", body: "b", subject: .epic(EpicRef(repo: "a/b", issue: 1))).epic == EpicRef(repo: "a/b", issue: 1))
    #expect(AppNotification(.chatDone, title: "t", body: "b", subject: .session(SessionKey(thisMac: "s"))).session == SessionKey(thisMac: "s"))
    #expect(AppNotification(.problem, title: "t", body: "b").epic == nil)
    #expect(AppNotification(.test, title: "t", body: "b").isTest)
}

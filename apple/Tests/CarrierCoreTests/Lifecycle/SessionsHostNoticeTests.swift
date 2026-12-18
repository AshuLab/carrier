import Testing
@testable import CarrierCore

@Test func nothingMissingIsNoNotice() {
    #expect(sessionsHostNotice(missing: [], bundle: english.bundle, locale: english.locale) == nil)
}

@Test func theNoticeNamesWhatIsMissingAndWhereToFixIt() throws {
    let one = try #require(sessionsHostNotice(missing: ["carrier"], bundle: english.bundle, locale: english.locale))
    #expect(one.title == "The sessions service cannot start")
    #expect(one.line == "The app did not find carrier. This app has no engine inside and Homebrew has none either: run brew install ashulab/tap/carrier in Terminal.")
    let both = try #require(sessionsHostNotice(missing: ["node", "carrier"], bundle: english.bundle, locale: english.locale))
    #expect(both.line.contains("node and carrier") && both.line.contains("brew install ashulab/tap/carrier"))
    let node = try #require(sessionsHostNotice(missing: ["node"], bundle: english.bundle, locale: english.locale)).line
    #expect(node == "The app did not find node. Install Node.js 22 or newer from nodejs.org, then press Detect on the Server page in Settings.")
}

@Test func settingsShowsTheOlderHostNoticeWhileARestartIsAdvisedAndNotOtherwise() {
    #expect(settingsRestartNotice(restartAdvised: true, bundle: english.bundle, locale: english.locale) == sessionsHostRestartNotice(bundle: english.bundle, locale: english.locale))
    #expect(settingsRestartNotice(restartAdvised: false, bundle: english.bundle, locale: english.locale) == nil)
}

import Testing
@testable import CarrierCore

@Test func nothingMissingIsAGreenBanner() {
    let banner = readinessBanner(missing: [], detecting: false, bundle: english.bundle, locale: english.locale)
    #expect(banner.state == .ready)
    #expect(banner.title == "Start Fleet is ready")
}

@Test func whatIsMissingIsNamedInTheBanner() {
    #expect(readinessBanner(missing: ["carrier"], detecting: false, bundle: english.bundle, locale: english.locale).state == .missing)
    #expect(readinessBanner(missing: ["carrier"], detecting: false, bundle: english.bundle, locale: english.locale).title == "Fleet needs carrier to start")
    #expect(readinessBanner(missing: ["node"], detecting: false, bundle: english.bundle, locale: english.locale).title == "Fleet needs node to start")
}

@Test func whileDetectingTheBannerSaysSoWhateverIsMissing() {
    #expect(readinessBanner(missing: [], detecting: true, bundle: english.bundle, locale: english.locale).state == .detecting)
    #expect(readinessBanner(missing: ["carrier"], detecting: true, bundle: english.bundle, locale: english.locale).state == .detecting)
}

@Test func whenSomethingIsMissingTheBannerPointsToProgramsOnTheEnginePage() {
    let detail = readinessBanner(missing: ["carrier"], detecting: false, bundle: english.bundle, locale: english.locale).detail
    #expect(detail == "This app doesn’t include Carrier’s engine. Install carrier with Homebrew, or choose your own copy under Programs, then press Check again.")
}

@Test func aMissingNodeIsNotSaidToBeAMissingEngine() {
    let detail = readinessBanner(missing: ["node"], detecting: false, bundle: english.bundle, locale: english.locale).detail
    #expect(detail == "carrier was found, but it needs Node.js 22 or newer. Install it, then press Check again.")
}

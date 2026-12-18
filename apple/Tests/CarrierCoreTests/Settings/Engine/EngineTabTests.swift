import Testing
@testable import CarrierCore

@Test func aMissingNodeIsNotSaidToBeAMissingEngine() {
    let detail = readinessBanner(missing: ["node"], detecting: false, bundle: english.bundle, locale: english.locale).detail
    #expect(detail == "carrier was found, but it needs Node.js 22 or newer. Install it, then press Check again.")
}

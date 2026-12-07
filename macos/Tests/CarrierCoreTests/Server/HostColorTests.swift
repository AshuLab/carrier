import Foundation
import Testing
@testable import CarrierCore

// The colors of a host (`HostColor`) and what they share with an account's (`AccountColor`, the vocabulary of providers.json, which they do not extend).

@Test func aHostHasFifteenColorsAndTheNamesOfAnAccountKeepTheirRawValuesAndOrder() {
    #expect(HostColor.allCases.count == 15)
    #expect(AccountColor.allCases.count == 13, "the account's set is not extended for hosts")
    #expect(HostColor.allCases.map(\.rawValue).filter { $0 != "lime" && $0 != "fuchsia" } == AccountColor.allCases.map(\.rawValue))
    #expect(Set(HostColor.allCases.map(\.rawValue)).count == 15)
    #expect(AccountColor(rawValue: "lime") == nil && AccountColor(rawValue: "fuchsia") == nil)
    #expect(HostColor.allCases.map(\.rawValue) == [
        "red", "orange", "yellow", "lime", "green", "teal", "blue", "purple", "fuchsia", "pink", "mint", "cyan", "indigo", "brown", "gray",
    ], "the order of the popover: lime between yellow and green, fuchsia between purple and pink")
    #expect(ProjectColor.allCases.allSatisfy { HostColor(rawValue: $0.rawValue) != nil }, "every name of a project is one of a host's")
}

@Test func theColorsOfAHostAreNamedInBothLanguagesAndNoTwoShareAName() {
    for language in [english, spanish] {
        let titles = HostColor.allCases.map { $0.title(bundle: language.bundle, locale: language.locale) }
        #expect(titles.allSatisfy { $0.isEmpty == false })
        #expect(Set(titles).count == 15)
    }
    #expect(HostColor.lime.title(bundle: english.bundle, locale: english.locale) == "Lime" && HostColor.fuchsia.title(bundle: english.bundle, locale: english.locale) == "Fuchsia")
    #expect(HostColor.lime.title(bundle: spanish.bundle, locale: spanish.locale) == "Lima" && HostColor.fuchsia.title(bundle: spanish.bundle, locale: spanish.locale) == "Fucsia")
    for color in AccountColor.allCases {
        let host = HostColor(rawValue: color.rawValue)!
        #expect(host.title(bundle: english.bundle, locale: english.locale) == color.title(bundle: english.bundle, locale: english.locale), "\(color)")
        #expect(host.title(bundle: spanish.bundle, locale: spanish.locale) == color.title(bundle: spanish.bundle, locale: spanish.locale), "\(color)")
    }
}

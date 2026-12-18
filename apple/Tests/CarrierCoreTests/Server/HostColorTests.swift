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


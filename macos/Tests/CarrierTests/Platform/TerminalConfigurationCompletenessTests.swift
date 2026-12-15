import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// Every setting of the terminal package is either a preference of Settings › Terminal or one the app sets itself, named here with the reason.
/// A setting the package adds later that nobody mapped fails `everySettingOfThePackageIsAPreferenceOrSetByTheApp`, naming it, so it cannot be forgotten.
/// "Mapped to a preference" is a row of `TerminalDefaultsTests` (its table of preference, setting and default), which also compares the default with the package's.
@Suite struct TerminalConfigurationCompletenessTests {
    /// The settings the app sets itself, by their path in `TerminalConfiguration`, and why none is a preference.
    static let setByTheApp: [String: String] = [
        "shell.arguments": "a pane that runs a command is started with `-lc` and the command, and a shell has none: the package needs them empty to install the hooks (`CarrierTerminalStore.sessionConfiguration`)",
        "shell.integrationDirectory": "the app keeps the folder where the shell hooks are written (its cache folder); the Shell integration preference chooses whether it is used",
    ]

    /// The path of every setting in a value, found by reflection: the package's own structs are groups (walked into), anything else is one setting.
    /// A colour is one setting (not its three numbers), the theme is walked into, and a list of colours (the palette) is one setting per colour.
    /// An optional is one setting, whether it is set or not, and so is any other list, an enum or a number.
    static func settingPaths(of value: Any, prefix: String = "") -> [String] {
        let typeName = String(reflecting: type(of: value))
        let mirror = Mirror(reflecting: value)
        // by the type and not by a cast: an empty list of anything else would cast to a list of colours too
        if type(of: value) == [RGB].self, let colours = value as? [RGB] { return colours.indices.map { "\(prefix).\($0)" } }
        guard mirror.displayStyle == .struct, typeName.hasPrefix("CarrierTerminal."), typeName != String(reflecting: RGB.self) else { return [prefix] }
        return mirror.children.flatMap { child in
            settingPaths(of: child.value, prefix: prefix.isEmpty ? (child.label ?? "?") : prefix + "." + (child.label ?? "?"))
        }
    }

    /// The settings that are neither mapped to a preference nor named as set by the app.
    static func unaccounted(_ settings: [String], mapped: Set<String>, setByTheApp: Set<String>) -> [String] {
        settings.filter { mapped.contains($0) == false && setByTheApp.contains($0) == false }.sorted()
    }

    @Test func everySettingOfThePackageIsAPreferenceOrSetByTheApp() {
        let settings = Self.settingPaths(of: TerminalConfiguration())
        let left = Self.unaccounted(settings, mapped: TerminalDefaultsTests.mappedSettings, setByTheApp: Set(Self.setByTheApp.keys))
        #expect(left.isEmpty, "a setting of TerminalConfiguration with no preference and not named as set by the app (add a row to TerminalDefaultsTests, or name it in setByTheApp with its reason): \(left)")
    }

    /// What is wrong with the two lists: an entry for a setting the package no longer has (stale), and a setting in both (double).
    static func listProblems(settings: Set<String>, mapped: Set<String>, named: Set<String>) -> [String] {
        mapped.subtracting(settings).sorted().map { "mapped in the defaults table but not a setting of the package: \($0)" }
            + named.subtracting(settings).sorted().map { "named as set by the app but not a setting of the package: \($0)" }
            + mapped.intersection(named).sorted().map { "both a preference and set by the app: \($0)" }
    }

    /// The check is not vacuous: a stale entry and a double one fail it.
    @Test func aStaleOrADoubleEntryFailsTheCheck() {
        let settings: Set = ["a", "b", "c"]
        #expect(Self.listProblems(settings: settings, mapped: ["a", "b"], named: ["c"]).isEmpty)
        #expect(Self.listProblems(settings: settings, mapped: ["a", "gone"], named: ["c"]) == ["mapped in the defaults table but not a setting of the package: gone"])
        #expect(Self.listProblems(settings: settings, mapped: ["a"], named: ["c", "gone"]) == ["named as set by the app but not a setting of the package: gone"])
        #expect(Self.listProblems(settings: settings, mapped: ["a", "b"], named: ["b", "c"]) == ["both a preference and set by the app: b"])
    }

    /// The walk reads the value, so a field added to a group of the package shows up with no list to keep in step.
    @Test func theWalkSeesAFieldOfAStructOfThePackage() {
        let paths = Self.settingPaths(of: [TerminalConfiguration.Behavior()]) // an array is one setting: it is not walked
        #expect(paths == [""])
        let behavior = Self.settingPaths(of: TerminalConfiguration().behavior, prefix: "behavior")
        #expect(behavior.contains("behavior.bell") && behavior.contains("behavior.scrollbackBytes"))
    }
}

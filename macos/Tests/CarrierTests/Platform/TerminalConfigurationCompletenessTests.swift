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
        "appearance.backgroundOpacity": "it follows Translucent windows: the pane paints no background of its own over the glass",
        "shell.arguments": "a pane that runs a command is started with `-lc` and the command; a shell has none (`CarrierTerminalStore.sessionConfiguration`)",
        "shell.workingDirectory": "the tab's own folder",
        "shell.integrationDirectory": "the app's cache folder where the shell hooks are written",
        "shell.environment": "the account's variables of a pane (`CLAUDE_CONFIG_DIR`, `CODEX_HOME`) and the ones the pane was made with",
        "shell.unsetEnvironment": "the Claude session variables a shell started from the app must not inherit",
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

    @Test func theListsNameNoSettingThatIsGoneOrThatIsBothMappedAndSetByTheApp() {
        let settings = Set(Self.settingPaths(of: TerminalConfiguration()))
        let mapped = TerminalDefaultsTests.mappedSettings
        #expect(mapped.subtracting(settings).isEmpty, "mapped in the defaults table but not a setting of the package: \(mapped.subtracting(settings).sorted())")
        let named = Set(Self.setByTheApp.keys)
        #expect(named.subtracting(settings).isEmpty, "named as set by the app but not a setting of the package: \(named.subtracting(settings).sorted())")
        #expect(mapped.isDisjoint(with: named), "both a preference and set by the app: \(mapped.intersection(named).sorted())")
        #expect(Self.setByTheApp.values.allSatisfy { $0.isEmpty == false })
    }

    @Test func theWalkFindsTheNestedSettingsAndTreatsAnOptionalAsOne() {
        let settings = Self.settingPaths(of: TerminalConfiguration())
        #expect(settings.contains("style") && settings.contains("blocks.statusBars.succeeded") && settings.contains("blocks.hover.cornerRadius"))
        #expect(settings.contains("blocks.colors") && settings.contains("blocks.hover.color"), "an optional is one setting, set or not")
        let theme = ["foreground", "background", "cursor", "cursorText", "bold", "selection", "searchMatch", "searchCurrent"].map { "appearance.theme.\($0)" }
        #expect(theme.allSatisfy(settings.contains), "each colour of the theme is a setting of its own")
        #expect((0..<16).allSatisfy { settings.contains("appearance.theme.palette.\($0)") } && settings.contains("appearance.theme") == false)
        #expect(settings.contains { $0.hasPrefix("appearance.theme.foreground.") } == false, "a colour is one setting, not its three numbers")
        var configuration = TerminalConfiguration()
        configuration.blocks.colors = BlockColors(theme: .dark)
        #expect(Self.settingPaths(of: configuration).contains("blocks.colors"), "a set optional is still one setting")
        #expect(settings.count > 60, "about sixty settings and the app's own: \(settings.count)")
    }

    /// The check is not vacuous: a setting nobody listed is reported, and one that is listed is not.
    @Test func aSettingThatIsNeitherMappedNorNamedFailsTheCheck() {
        let settings = Self.settingPaths(of: TerminalConfiguration()) + ["behavior.somethingTheNextVersionAdds", "blocks.hover.glow"]
        let left = Self.unaccounted(settings, mapped: TerminalDefaultsTests.mappedSettings, setByTheApp: Set(Self.setByTheApp.keys))
        #expect(left.contains("behavior.somethingTheNextVersionAdds") && left.contains("blocks.hover.glow"))
        #expect(Self.unaccounted(["a"], mapped: ["a"], setByTheApp: []).isEmpty && Self.unaccounted(["a"], mapped: [], setByTheApp: ["a"]).isEmpty)
        #expect(Self.unaccounted(["a"], mapped: [], setByTheApp: []) == ["a"])
    }

    /// The walk reads the value, so a field added to a group of the package shows up with no list to keep in step.
    @Test func theWalkSeesAFieldOfAStructOfThePackage() {
        let paths = Self.settingPaths(of: [TerminalConfiguration.Behavior()]) // an array is one setting: it is not walked
        #expect(paths == [""])
        let behavior = Self.settingPaths(of: TerminalConfiguration().behavior, prefix: "behavior")
        #expect(behavior.contains("behavior.bell") && behavior.contains("behavior.scrollbackBytes"))
    }
}

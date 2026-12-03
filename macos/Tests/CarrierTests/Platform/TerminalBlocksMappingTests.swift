import CarrierTerminal
import Foundation
import Testing
@testable import Carrier
@testable import CarrierCore

/// Settings › Terminal › Blocks against the terminal package: the same ranges, and what the preferences become in the configuration a pane is given.
@Suite struct TerminalBlocksMappingTests {
    private func configuration(_ edit: (inout TerminalBlocksSettings) -> Void) -> TerminalConfiguration {
        var blocks = TerminalBlocksSettings()
        edit(&blocks)
        let settings = TerminalSettings(blocks: blocks)
        let profile = TerminalAppearanceProfile(theme: .carrier, scheme: .dark, terminalSettings: settings)
        return TerminalAppearanceMapper.configuration(for: profile)
    }

    @Test func theRangesAreThePackages() {
        func same(_ app: ClosedRange<Double>, _ package: ClosedRange<CGFloat>) -> Bool {
            app.lowerBound == Double(package.lowerBound) && app.upperBound == Double(package.upperBound)
        }
        #expect(same(TerminalBlocksSettings.spacingRange, TerminalConfiguration.Blocks.spacingRange))
        #expect(same(TerminalBlocksSettings.statusBarWidthRange, TerminalConfiguration.Blocks.statusBarWidthRange))
        #expect(TerminalBlocksSettings.opacityRange == TerminalConfiguration.Blocks.opacityRange)
        #expect(same(TerminalBlocksSettings.hoverMarginRange, BlockHover.marginRange))
        #expect(same(TerminalBlocksSettings.hoverCornerRadiusRange, BlockHover.cornerRadiusRange))
    }

    @Test func aNumberOutsideItsRangeReachesThePaneClamped() {
        let high = configuration {
            $0.spacing = 99; $0.dividerOpacity = 9; $0.statusBarWidth = 99; $0.hoverMargin = 99; $0.hoverCornerRadius = 99
        }
        #expect(high.blocks.spacing == TerminalConfiguration.Blocks.spacingRange.upperBound)
        #expect(high.blocks.dividerOpacity == 1)
        #expect(high.blocks.statusBarWidth == TerminalConfiguration.Blocks.statusBarWidthRange.upperBound)
        #expect(high.blocks.hover.margin == BlockHover.marginRange.upperBound)
        #expect(high.blocks.hover.cornerRadius == BlockHover.cornerRadiusRange.upperBound)
        let low = configuration {
            $0.spacing = -3; $0.dividerOpacity = -1; $0.statusBarWidth = 0; $0.hoverMargin = -2; $0.hoverCornerRadius = -2
        }
        #expect(low.blocks.spacing == 0 && low.blocks.dividerOpacity == 0 && low.blocks.statusBarWidth == 1)
        #expect(low.blocks.hover.margin == 0 && low.blocks.hover.cornerRadius == 0)
    }

    @Test func aNumberThatIsNotFiniteIsTheLowerBoundAsInThePackage() {
        for bad in [Double.nan, .infinity, -.infinity] {
            let applied = configuration {
                $0.spacing = bad; $0.dividerOpacity = bad; $0.statusBarWidth = bad; $0.hoverMargin = bad; $0.hoverCornerRadius = bad
            }
            #expect(applied.blocks.spacing == 0 && applied.blocks.dividerOpacity == 0 && applied.blocks.statusBarWidth == 1, "\(bad)")
            #expect(applied.blocks.hover.margin == 0 && applied.blocks.hover.cornerRadius == 0, "\(bad)")
            // the package, given the same number directly, says the same
            var raw = TerminalConfiguration()
            raw.blocks.spacing = CGFloat(bad)
            raw.blocks.hover.cornerRadius = CGFloat(bad)
            #expect(raw.validated().blocks.spacing == TerminalConfiguration.Blocks.spacingRange.lowerBound, "\(bad)")
            #expect(raw.validated().blocks.hover.cornerRadius == BlockHover.cornerRadiusRange.lowerBound, "\(bad)")
        }
    }

    @Test func aStoredNumberOutsideItsRangeReachesThePaneClamped() {
        let suite = "carrier.terminal.blocks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(500.0, forKey: Preference.terminalBlocksSpacing.name)
        defaults.set(-4.0, forKey: Preference.terminalBlocksStatusBarWidth.name)
        let preferences = AppPreferences(defaults: defaults)
        let profile = TerminalAppearanceMapper.makeProfile(theme: preferences.theme, scheme: .dark, preferences: preferences, translucent: false)
        let applied = TerminalAppearanceMapper.configuration(for: profile)
        #expect(applied.blocks.spacing == TerminalConfiguration.Blocks.spacingRange.upperBound)
        #expect(applied.blocks.statusBarWidth == TerminalConfiguration.Blocks.statusBarWidthRange.lowerBound)
    }

    @Test func followingTheThemeReachesThePackageAsNil() {
        let following = configuration { _ in }
        #expect(following.blocks.colors == nil && following.blocks.hover.color == nil)
    }

    @Test func aBarColourThatIsPickedLeavesTheOthersToTheTheme() throws {
        let own = RGBA(hex: 0x123456)
        let applied = configuration { $0.failedColor = own }
        let colors = try #require(applied.blocks.colors)
        let theme = BlockColors(theme: applied.appearance.theme)
        #expect(colors.failed == RGB(own))
        #expect(colors.succeeded == theme.succeeded && colors.running == theme.running)
        let all = configuration { $0.succeededColor = own; $0.failedColor = own; $0.runningColor = own; $0.hoverColor = own }
        #expect(all.blocks.colors == BlockColors(succeeded: RGB(own), failed: RGB(own), running: RGB(own)))
        #expect(all.blocks.hover.color == RGB(own))
    }

    @Test func everySettingReachesItsPackageSetting() {
        let applied = configuration {
            $0.spacing = 2; $0.showDividers = false; $0.dividerOpacity = 0.5
            $0.statusBarSucceeded = true; $0.statusBarFailed = false; $0.statusBarRunning = false; $0.statusBarWidth = 5
            $0.hoverBorder = true; $0.hoverMargin = 9; $0.hoverCornerRadius = 11
            $0.tintFailures = false; $0.showDuration = false; $0.pinCommand = false
        }
        let blocks = applied.blocks
        #expect(blocks.spacing == 2 && blocks.showDividers == false && blocks.dividerOpacity == 0.5)
        #expect(blocks.statusBars == StatusBars(succeeded: true, failed: false, running: false) && blocks.statusBarWidth == 5)
        #expect(blocks.hover.border && blocks.hover.margin == 9 && blocks.hover.cornerRadius == 11)
        #expect(blocks.tintFailures == false && blocks.showDuration == false && blocks.pinCommand == false)
    }

    @Test func theBarAndTheActionsOfABlockReachThePackage() {
        let defaults = configuration { _ in }.blocks
        #expect(defaults.showBar && defaults.actions == Set(BlockAction.allCases), "what shows today")
        let some = configuration { $0.showBar = false; $0.copyCommand = false; $0.selectOutput = false }.blocks
        #expect(some.showBar == false && some.actions == [.copyOutput, .runAgain])
        #expect(configuration { $0.copyCommand = false; $0.copyOutput = false; $0.selectOutput = false; $0.runAgain = false }.blocks.actions.isEmpty)
    }
}

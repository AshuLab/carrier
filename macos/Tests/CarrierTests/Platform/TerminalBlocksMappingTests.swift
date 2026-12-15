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
}

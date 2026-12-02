import Testing

@testable import CarrierCore

/// ⌘+, ⌘- and ⌘0: one point a step, inside the font size range Settings › Terminal uses, and Actual Size is no size of the pane's own.
@Suite struct TerminalTextZoomTests {
    @Test func aStepIsOnePointAndTheEndsOfTheRangeHold() {
        #expect(TerminalTextZoom.bigger.size(from: 14) == 15)
        #expect(TerminalTextZoom.smaller.size(from: 14) == 13)
        #expect(TerminalTextZoom.bigger.size(from: TerminalSettings.fontSizeRange.upperBound) == TerminalSettings.fontSizeRange.upperBound)
        #expect(TerminalTextZoom.smaller.size(from: TerminalSettings.fontSizeRange.lowerBound) == TerminalSettings.fontSizeRange.lowerBound)
        #expect(TerminalTextZoom.bigger.size(from: 23.5) == 24)
        #expect(TerminalTextZoom.smaller.size(from: 9.5) == 9)
    }

    @Test func everyStepFromTheLowestToTheHighestSizeIsOneInside() {
        var size = TerminalSettings.fontSizeRange.lowerBound
        var steps = 0
        while let next = TerminalTextZoom.bigger.size(from: size), next != size {
            #expect(next - size == 1)
            size = next
            steps += 1
        }
        #expect(size == TerminalSettings.fontSizeRange.upperBound && steps == 15)
    }

    @Test func actualSizeIsNoSizeOfTheirOwn() {
        #expect(TerminalTextZoom.actual.size(from: 20) == nil)
    }

    @Test func aSizeThatIsNotANumberLandsInsideTheRange() throws {
        for zoom in [TerminalTextZoom.bigger, .smaller] {
            for bad in [Double.nan, .infinity, -.infinity] {
                let size = try #require(zoom.size(from: bad))
                #expect(TerminalSettings.fontSizeRange.contains(size))
            }
        }
    }
}

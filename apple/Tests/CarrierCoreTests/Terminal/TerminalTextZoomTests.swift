import Testing

@testable import CarrierCore

/// ⌘+, ⌘- and ⌘0: one point a step, inside the font size range Settings › Terminal uses, and Actual Size is no size of the pane's own.
@Suite struct TerminalTextZoomTests {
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

    @Test func aSizeThatIsNotANumberLandsInsideTheRange() throws {
        for zoom in [TerminalTextZoom.bigger, .smaller] {
            for bad in [Double.nan, .infinity, -.infinity] {
                let size = try #require(zoom.size(from: bad))
                #expect(TerminalSettings.fontSizeRange.contains(size))
            }
        }
    }
}

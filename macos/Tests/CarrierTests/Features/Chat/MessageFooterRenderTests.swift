import CarrierUI
import SwiftUI
import Testing
@testable import CarrierCore
@testable import Carrier

// What the line under a message draws for each set of parts, and that a line that comes into view moves nothing. Which parts there are is decided in CarrierCore (`MessageFooterTests`).
@MainActor @Suite struct MessageFooterRenderTests {
    private let facts = MessageFooterFacts(TurnSummary(model: "claude-sonnet-5-5", duration: "26s", output: 2_104, contextTokens: 234_712))

    private func footer(_ parts: MessageFooterParts, withActions: Bool = true) -> some View {
        MessageFooter(
            parts: parts, facts: facts, agent: "claude", host: "local", actions: withActions ? MessageFooterActions(copy: {}, copyPlain: {}, reply: {}, fork: {}) : nil
        ) { MessageTimeLabel(ms: 1_700_000_000_000) }
        .frame(width: 560).background(Color.white)
    }

    private func pixels(_ parts: MessageFooterParts) -> Data? { ImageRenderer(content: footer(parts)).nsImage?.tiffRepresentation }

    private func size(_ parts: MessageFooterParts, withActions: Bool = true) -> CGSize {
        NSHostingView(rootView: footer(parts, withActions: withActions)).fittingSize
    }

    @Test func eachPartIsDrawnOnlyWhenItIsInTheParts() throws {
        let nothing = try #require(pixels([]))
        for part in [MessageFooterParts.buttons, .time, .details] { #expect(try #require(pixels(part)) != nothing) }
        #expect(try #require(pixels([.buttons, .time, .details])) != (try #require(pixels(.buttons))))
    }

    @Test func showingThePartsMovesNothing() {
        // the line is 24 pt tall with any parts, so it comes into view and goes with nothing around it moving
        for parts in [MessageFooterParts([]), .time, .buttons, .details, [.buttons, .time, .details]] { #expect(size(parts).height == 24) }
        #expect(size([]).height == size([.buttons, .time, .details]).height)
    }

    @Test func forkKeepsItsPlaceWhileItCannotBePressed() {
        func line(_ canFork: Bool) -> some View {
            MessageFooter(parts: [.buttons, .details], facts: facts, agent: "claude", host: "local", actions: MessageFooterActions(copy: {}, fork: {}, canFork: canFork)).fixedSize().background(Color.white)
        }
        #expect(NSHostingView(rootView: line(true)).fittingSize == NSHostingView(rootView: line(false)).fittingSize)
        #expect(ImageRenderer(content: line(true)).nsImage?.tiffRepresentation != ImageRenderer(content: line(false)).nsImage?.tiffRepresentation)
    }

    @Test func theLineOfATurnWithNoAnswerHasNoButtons() {
        #expect(size(.line, withActions: false).height == 24)
    }

    // the line of an answer is at the left and the one of the person's own message at the right, and the numbers sit next to the chip and not at the far edge
    @Test func theLineIsAtTheEdgeOfItsMessageAndTheNumbersAreNextToTheChip() throws {
        func ink(trailing: Bool, parts: MessageFooterParts) throws -> ClosedRange<Int> {
            let view = MessageFooter(parts: parts, facts: facts, agent: "claude", host: "local", actions: MessageFooterActions(copy: {}), trailing: trailing) { Text("14:32") }
                .frame(width: 560).background(Color.white)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            let data = try #require(image.dataProvider?.data) as Data
            let bytesPerRow = image.bytesPerRow, bytesPerPixel = image.bitsPerPixel / 8
            var columns: [Int] = []
            for x in 0..<image.width where (0..<image.height).contains(where: { y in data[y * bytesPerRow + x * bytesPerPixel] < 200 }) { columns.append(x) }
            return try #require(columns.first)...(try #require(columns.last))
        }
        #expect(try ink(trailing: false, parts: .buttons).lowerBound < 40)
        #expect(try ink(trailing: true, parts: .buttons).upperBound > 520)
        // with the time in view the buttons stay where they were
        #expect(try ink(trailing: true, parts: [.buttons, .time]).upperBound == ink(trailing: true, parts: .buttons).upperBound)
        // what is drawn starts at the edge: a part that is not drawn leaves no gap before the ones that are
        #expect(try ink(trailing: false, parts: .details).lowerBound < 20)
        #expect(try ink(trailing: false, parts: .time).lowerBound < 5)
        // the chip and the numbers are one group: no more than a gap's width between them
        #expect(try ink(trailing: false, parts: .details).upperBound < 300)
    }
}



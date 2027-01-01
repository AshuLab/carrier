#if os(macOS)
import AppKit
import SwiftUI
import Testing

@testable import CarrierCore
@testable import CarrierUI

/// The size of what the activity draws: macOS gives the open view 160 points of height, and it made it between 240 and 300 wide, by its content.
@MainActor @Suite struct FleetActivityViewsTests {
    private typealias Content = FleetActivityContent

    /// What the first row and the system's own margins take, seen on macOS 27.3: the baseline's view of 137 points has 91 under it.
    private let firstRow: CGFloat = 46

    private let long = String(repeating: "A checkout in one step for every shop ", count: 20)

    private func content(_ language: String, lead: Content.Tone = .working, titleLines: Int = 2, count: Int) -> Content {
        let bundle = Copy.bundle(language)
        let step = Copy.epicsTimelineNoun(kind: .refine, bundle: bundle)
        let rows = count > 3 && lead.wantsPerson ? 1 : 2
        let row = Content.Several.Row(title: long, step: step, tone: .working)
        return Content(
            lead: .init(repo: "tienda-web", title: long, titleLines: titleLines, step: lead.wantsPerson ? Copy.epicsStateNeedsAttention(bundle: bundle) : step, narrow: .symbol("eye.fill"), tone: lead, line: long),
            several: .init(
                count: count, title: Copy.fleetActivityEpics(count: count, bundle: bundle), rows: Array(repeating: row, count: min(rows, count - 1)),
                more: count > 3 ? Copy.epicsMenuMore(count: count - 1 - rows, bundle: bundle) : nil))
    }

    private func height(_ content: Content, width: CGFloat) -> CGFloat {
        NSHostingController(rootView: FleetActivityBottom(content, stale: false)).sizeThatFits(in: CGSize(width: width, height: 1000)).height
    }

    @Test(arguments: ["en", "es"], [240.0, 300]) func aListFitsInTheHeightOfTheSystem(language: String, width: Double) {
        for count in 2...12 {
            for (tone, titleLines) in [(Content.Tone.working, 2), (.needsYou, 2), (.needsYou, 1), (.failed, 1)] {
                let height = height(content(language, lead: tone, titleLines: titleLines, count: count), width: width)
                #expect(height + firstRow <= 160, "\(count) epics, \(tone), \(titleLines) lines: \(height)")
            }
        }
    }

    /// A row is one line whatever its title, so the step beside it has its whole width.
    @Test func aLongTitleTakesNoMoreRoomThanAShortOne() {
        let long = content("es", count: 3)
        var short = long
        short.lead.title = "a"
        short.several?.rows = (long.several?.rows ?? []).map { .init(title: "a", step: $0.step, tone: $0.tone) }
        #expect(height(long, width: 240) == height(short, width: 240))
    }

    /// The side before the camera has the room of the other one, 94 points at least.
    @Test func theCountFitsBesideTheMark() {
        let width = NSHostingController(rootView: FleetActivityLeading(content("es", count: 88))).sizeThatFits(in: CGSize(width: 1000, height: 100)).width
        #expect(width > 30 && width <= 94, "\(width)")
    }
}
#endif

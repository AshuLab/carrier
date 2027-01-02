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

    /// How much smaller than the values given to SwiftUI the island draws: the 91 are 107 here.
    private let drawn: CGFloat = 0.85

    private let long = String(repeating: "A checkout in one step for every shop ", count: 20)

    private func content(_ language: String, lead: Content.Tone = .working, titleLines: Int = 2, count: Int) -> Content {
        let bundle = Copy.bundle(language)
        let step = Copy.epicsTimelineNoun(kind: .refine, bundle: bundle)
        let hasButton = [.needsYou, .failed, .ready].contains(lead)
        let rows = hasButton ? 0 : 2
        let row = Content.Several.Row(title: long, step: step, tone: .working, spoken: step)
        return Content(
            lead: .init(repo: "tienda-web", title: long, titleLines: titleLines, step: hasButton ? Copy.epicsStateNeedsAttention(bundle: bundle) : step, name: step, narrow: .symbol("eye.fill"), tone: lead, line: long,
                button: hasButton ? .init(title: Copy.epicsTimelineOpenPr(bundle: bundle), address: .epic(repo: "acme/tienda-web", issue: 128)) : nil,
                steps: hasButton || count > 1 ? nil : .init(done: 3, toCome: 2, since: .now), spoken: step),
            several: count == 1 ? nil : .init(
                count: count, title: Copy.fleetActivityEpics(count: count, bundle: bundle), rows: Array(repeating: row, count: min(rows, count - 1)),
                more: count - 1 > rows ? Copy.epicsMenuMore(count: count - 1 - rows, bundle: bundle) : nil),
            noNews: Copy.fleetActivityNoNews(bundle: bundle))
    }

    private func height(_ content: Content, width: CGFloat, stale: Bool = false) -> CGFloat {
        NSHostingController(rootView: FleetActivityBottom(content, stale: stale, scheme: "dev.ashulab.carrier")).sizeThatFits(in: CGSize(width: width, height: 1000)).height
    }

    @Test(arguments: ["en", "es"], [240.0, 300]) func aListFitsInTheHeightOfTheSystem(language: String, width: Double) {
        for count in 2...12 {
            let height = height(content(language, count: count), width: width)
            #expect(height + firstRow <= 160, "\(count) epics: \(height)")
        }
    }

    /// The longest question or reason, with one epic and with others behind it.
    @Test(arguments: ["en", "es"], [240.0, 300]) func anEpicWithItsButtonFitsInTheHeightOfTheSystem(language: String, width: Double) {
        for count in [1, 2, 12] {
            for (tone, titleLines) in [(Content.Tone.needsYou, 2), (.needsYou, 1), (.failed, 1), (.ready, 1)] {
                let content = content(language, lead: tone, titleLines: titleLines, count: count), height = height(content, width: width)
                #expect(height * drawn + firstRow <= 160, "\(count) epics, \(tone), \(titleLines) lines: \(height)")
                // the button is a whole one, with its three lines over it
                var words = content
                words.lead.button?.address = .epic(repo: "no address", issue: 1)
                #expect(height == self.height(words, width: width) + 50)
                #expect(height >= 120)
            }
        }
    }

    /// The longest title and line, each in its two lines, and the steps under them.
    @Test(arguments: ["en", "es"], [240.0, 300]) func anEpicWithItsStepsFitsInTheHeightOfTheSystem(language: String, width: Double) {
        let content = content(language, count: 1), height = height(content, width: width)
        #expect(height * drawn + firstRow <= 160, "\(height)")
        // the bar is there, 8 high and 14 under the words, and the time takes no height
        var words = content
        words.lead.steps = nil
        #expect(height == self.height(words, width: width) + 22)
        // and a title of one line with a short line is as high as the baseline's, at the width it had
        var short = content
        (short.lead.title, short.lead.line) = ("One-step checkout", "Making the change")
        #expect(self.height(short, width: 280) * drawn + firstRow <= 116)
    }

    /// What says that it is old takes a place that was another's.
    @Test(arguments: ["en", "es"], [240.0, 300]) func anOldOneIsNoHigher(language: String, width: Double) {
        for count in 1...12 {
            for tone in [Content.Tone.working, .needsYou] {
                let content = content(language, lead: tone, count: count), height = height(content, width: width, stale: true)
                #expect(height * (count > 1 && tone == .working ? 1 : drawn) + firstRow <= 160, "\(count) epics, \(tone): \(height)")
            }
        }
    }

    @Test func anOldOneSaysSoToVoiceOver() {
        let content = content("en", count: 1)
        #expect(content.spokenAlone(stale: true) == content.lead.spokenAlone + ", No recent news")
        #expect(content.spokenAlone(stale: false) == content.lead.spokenAlone)
    }

    /// 20 each step and 5 between them, and the current one has the rest, cut in its slices, 2 apart.
    @Test func theBarHasTheMeasuresOfTheBaseline() {
        let widths = FleetActivityBar.Widths(.init(done: 2, toCome: 3, slices: .init(done: 3, total: 5), since: .now), width: 255)
        #expect((widths.step, widths.gap, widths.current) == (20, 5, 130))
        #expect(widths.slice == 24.4)
        #expect(FleetActivityBar.Widths(.init(done: 1, toCome: 1, since: .now), width: 200).slice == 0)
    }

    @Test(arguments: [200.0, 260]) func aLongRunOfReviewsOrOfSlicesStaysInsideTheBar(width: Double) {
        for others in 2...40 {
            let widths = FleetActivityBar.Widths(.init(done: others - 1, toCome: 1, slices: .init(done: 1, total: 60), since: .now), width: width)
            #expect(widths.current > 59.999 && widths.step > 0)
            #expect(abs(widths.current + CGFloat(others) * (widths.step + widths.gap) - width) < 0.001)
            // too many to be told apart
            #expect(widths.slice == 0)
        }
    }

    /// A row is one line whatever its title, so the step beside it has its whole width.
    @Test func aLongTitleTakesNoMoreRoomThanAShortOne() {
        let long = content("es", count: 3)
        var short = long
        short.lead.title = "a"
        short.several?.rows = (long.several?.rows ?? []).map { .init(title: "a", step: $0.step, tone: $0.tone, spoken: $0.spoken) }
        #expect(height(long, width: 240) == height(short, width: 240))
    }

    /// The closed and the narrow forms say whose it is and its step, and never the question, which only the open view says.
    @Test func voiceOverNamesTheEpicInEveryState() throws {
        func lead(_ fields: [String: Any]) throws -> Content.Epic {
            let epic: [String: Any] = [
                "repo": "acme/tienda-web", "issue": 128, "title": "One-step checkout", "status": "needs_human", "stage": "ship", "maxReviews": 5, "blockers": 0, "stageSince": 0, "finishedAt": 0, "issueUrl": "",
            ]
            let snapshot: [String: Any] = ["now": 0, "startedAt": 0, "repos": 1, "paused": false, "slots": ["busy": 1, "total": 3], "done": [Any](), "queue": [Any](), "epics": [epic.merging(fields) { $1 }]]
            let decoded = try decodeSnapshot(JSONSerialization.data(withJSONObject: snapshot))
            return try #require(fleetActivity(decoded, now: Date(timeIntervalSince1970: 1), bundle: Copy.bundle("en"), locale: Locale(identifier: "en_US"))).content.lead
        }
        let asks = try lead(["needsHumanKind": "agent_needs_human", "needsHumanReason": "Save the card for next time?"])
        #expect((asks.title, asks.spokenAlone, asks.spokenOpen) == ("Save the card for next time?", "One-step checkout, Needs you", "One-step checkout, Needs you"))
        let failed = try lead(["needsHumanKind": "timeout"])
        #expect((failed.spokenAlone, failed.spokenOpen) == ("One-step checkout, Failed", "Failed"))
        let runs = try lead(["status": "running", "stage": "review", "round": 1])
        #expect((runs.spokenAlone, runs.spokenOpen) == ("One-step checkout, Review 1, 1 of 3 steps done", "Review 1"))
        // what the screen shortens is said whole
        #expect(try lead(["status": "running", "lead": true]).spokenOpen == "Final review")
        #expect(try lead(["needsHumanKind": "usage_limit", "resumeAt": 3_600_000]).spokenOpen == "No quota")
    }

    /// The side before the camera has the room of the other one, 94 points at least.
    @Test func theCountFitsBesideTheMark() {
        let width = NSHostingController(rootView: FleetActivityLeading(content("es", count: 88))).sizeThatFits(in: CGSize(width: 1000, height: 100)).width
        #expect(width > 30 && width <= 94, "\(width)")
    }
}
#endif

import AppKit
import CarrierCore
import CarrierUI
import SwiftUI
import Testing
@testable import Carrier

/// The heights the rows of a test take, which can change while they are shown.
@MainActor @Observable private final class Heights {
    var of: [String: CGFloat] = [:]
    /// What a row has open under it, which grows as an unfolding card does.
    var unfolded: [String: CGFloat] = [:]
}

private struct TestRow: View {
    let id: String
    let heights: Heights
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: heights.of[id] ?? 60)
            RevealLayout(progress: (heights.unfolded[id] ?? 0) / 1000) { Color.clear.frame(height: 1000) }
        }
    }
}

@MainActor private final class Rig {
    let list = FeedListView()
    let heights = Heights()
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 500), styleMask: [.borderless], backing: .buffered, defer: false)
    var ids: [String]
    var nearTop = 0
    var place: FeedPlace?

    init(_ count: Int, opensAt place: FeedPlace? = nil, room: CGFloat = 0) {
        window.isReleasedWhenClosed = false
        ids = (0..<count).map { "r\($0)" }
        for (index, id) in ids.enumerated() { heights.of[id] = 40 + CGFloat((index * 97) % 300) }
        let heights = heights
        list.reducesMotion = { false }
        list.surroundings.width = 500
        list.surroundings.content = { AnyView(TestRow(id: $0.id, heights: heights)) }
        list.geometry.gap = 12
        list.geometry.padding = 16
        list.report.nearTop = { [weak self] in self?.nearTop += 1 }
        list.report.place = { [weak self] in self?.place = $0 }
        list.frame = window.contentView!.bounds
        window.contentView!.addSubview(list)
        list.cover(top: 50, bottom: 100)
        list.leave(room: room)
        show(opensAt: place)
    }

    static func entry(_ id: String, message: Bool = false) -> FeedEntry {
        FeedEntry(id: id, content: .row(FeedRowContent(
            row: message ? .user(id: id, text: "") : .line(id: id, text: ""), time: nil, summary: nil, pinned: false, agent: "", host: "", commands: [], offersWayOut: false, work: WorkState(live: false, waiting: false, since: nil), forkAt: nil, mention: nil)))
    }

    func show(opensAt place: FeedPlace? = nil) {
        list.update(ids.map { Self.entry($0) }, opensAt: place)
        settle()
    }

    /// Lays the window out as a frame does, and lets what was left for the next turns run.
    func settle() {
        for _ in 0..<30 {
            window.contentView!.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.002))
        }
    }

    /// The person scrolls: the feed is told as the wheel tells it.
    func scroll(by points: CGFloat) {
        list.contentView.scroll(to: CGPoint(x: 0, y: list.contentView.bounds.minY + points))
        list.reflectScrolledClipView(list.contentView)
    }

    /// How far the end of the feed is from the top of the message box.
    var fromEnd: CGFloat { list.endOffset - list.offset }
    /// Where a row is under the header.
    func seen(_ id: String) -> CGFloat? { list.hosts[id].map { $0.frame.minY - list.seenTop } }

    /// Where a row is drawn now under the top of the screen, with the slide it may be on.
    func drawn(_ id: String) -> CGFloat? {
        list.hosts[id].map { $0.frame.minY - list.offset + ($0.layer?.presentation()?.transform.m42 ?? 0) }
    }

    /// Every row of the screen is drawn, at its own height and one under the other.
    var isWhole: Bool { isWhole(but: nil) }
    func isWhole(but other: String?) -> Bool {
        let rows = list.geometry.rows(from: list.offset, to: list.offset + list.contentView.bounds.height).map { list.geometry.ids[$0] }
        return rows.isEmpty == false && rows.allSatisfy { id in
            if id == other { return true }
            guard let host = list.hosts[id] else { return false }
            return abs(host.frame.height - (heights.of[id] ?? 60)) < 1 && abs(host.frame.minY - (list.geometry.top(of: id) ?? -1)) < 1
        }
    }
}

/// The wheel and a glide move with the display's frames, and a display that sleeps gives none.
private let displayAwake = Testing.ConditionTrait.enabled("needs the display awake") { CGDisplayIsAsleep(CGMainDisplayID()) == 0 }

@MainActor @Suite(.serialized) struct FeedListViewTests {
    @Test func itOpensAtItsEndWithTheScreenFullAndFewRowsMade() {
        let rig = Rig(800)
        #expect(abs(rig.fromEnd) < 1 && rig.isWhole && rig.list.isAtEnd)
        #expect(rig.list.hosts.count < 40)
        #expect(rig.place == nil)
    }

    @Test func aShortFeedStartsAtTheTop() {
        let rig = Rig(2)
        #expect(rig.seen("r0") == 16 && rig.isWhole && rig.nearTop > 0)
    }

    @Test func theScreenIsNeverBlankHoweverFastThePersonScrolls() {
        let rig = Rig(600)
        for step in [-3000, -40, -9000, 700, -20000, 15000, -350, 90000] as [CGFloat] {
            rig.scroll(by: step)
            #expect(rig.isWhole, "after \(step)")
        }
        #expect(rig.list.follow.following)
    }

    @Test func scrollingUpDoesNotMoveTheRowsMoreThanThePersonDid() throws {
        let rig = Rig(300)
        for _ in 0..<120 {
            let before = rig.list.geometry.place(at: rig.list.seenTop + 100, to: rig.list.seenTop + 400)
            let row = try #require(before?.row)
            let was = try #require(rig.seen(row))
            rig.scroll(by: -37)
            #expect(abs(try #require(rig.seen(row)) - was - 37) < 1)
            RunLoop.main.run(until: Date().addingTimeInterval(0.001))
        }
    }

    @Test func olderRowsGoInOnTopWithoutMovingTheOneThePersonReads() throws {
        let rig = Rig(60)
        rig.scroll(by: -2500)
        rig.settle()
        let row = try #require(rig.list.held?.row)
        let was = try #require(rig.seen(row))
        rig.ids = (0..<100).map { "older\($0)" } + rig.ids
        for index in 0..<100 { rig.heights.of["older\(index)"] = 30 + CGFloat(index * 7) }
        rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
        // in the same pass, not some frames later
        #expect(abs(try #require(rig.seen(row)) - was) < 1 && rig.isWhole)
        rig.settle()
        #expect(abs(try #require(rig.seen(row)) - was) < 1)
    }

    @Test func theEndIsFollowedAsItGrowsAndNotOnceThePersonLeftIt() throws {
        let rig = Rig(80)
        rig.heights.of["r79"] = 700
        rig.settle()
        #expect(abs(rig.fromEnd) < 1 && rig.isWhole)
        rig.ids.append("new")
        rig.show()
        #expect(abs(rig.fromEnd) < 1)
        // a little is enough to leave it
        rig.scroll(by: -10)
        rig.heights.of["new"] = 400
        rig.settle()
        #expect(rig.fromEnd > 300 && rig.list.follow.following == false && rig.place != nil)
        rig.scroll(by: rig.fromEnd)
        rig.heights.of["new"] = 500
        rig.settle()
        #expect(abs(rig.fromEnd) < 1)
    }

    @Test(displayAwake) func theWheelOverARowMovesTheFeed() throws {
        let rig = Rig(100)
        for _ in 0..<20 {
            let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 30, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)))
            let row = try #require(rig.list.hosts.values.first { $0.frame.intersects(rig.list.document.visibleRect) })
            row.scrollWheel(with: wheel)
            RunLoop.main.run(until: Date().addingTimeInterval(0.005))
        }
        rig.settle()
        #expect(rig.fromEnd > 300 && rig.fromEnd < 700 && rig.isWhole && rig.list.follow.following == false)
        // up to the first row and no further, and down to the last
        for (step, turns) in [(4000, 30), (-4000, 30)] as [(Int32, Int)] {
            for _ in 0..<turns {
                let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: step, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)))
                rig.list.scrollWheel(with: wheel)
                RunLoop.main.run(until: Date().addingTimeInterval(0.005))
                #expect(rig.isWhole)
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
            #expect(step > 0 ? abs(rig.list.seenTop) < 1 : abs(rig.fromEnd) < 1, "after \(step): \(rig.list.seenTop) \(rig.fromEnd)")
        }
    }

    @Test func whatThePersonUnfoldsGrowsUnderWhereTheyPressedAndLetsGoOfTheEnd() throws {
        let rig = Rig(60)
        let was = try #require(rig.seen("r58"))
        rig.list.pressed = ("r58", CACurrentMediaTime())
        rig.heights.of["r58"] = 900
        rig.settle()
        #expect(abs(try #require(rig.seen("r58")) - was) < 1 && rig.list.follow.following == false && rig.isWhole)
    }

    @Test func withFollowOffTheFeedOpensAtItsEndAndStaysWhereItIs() {
        let rig = Rig(40)
        rig.list.followsOutput = false
        rig.list.arrange()
        rig.ids.append("new")
        rig.show()
        #expect(rig.fromEnd > 50)
    }

    @Test func aMessageSentIsSeenWithFollowOffToo() {
        let rig = Rig(40)
        rig.list.followsOutput = false
        rig.list.arrange()
        rig.list.sent = CACurrentMediaTime()
        rig.list.go(to: .end)
        rig.list.update(rig.ids.map { Rig.entry($0) } + [Rig.entry("sent", message: true)], opensAt: nil)
        #expect(abs(rig.fromEnd) < 1)
        // and what comes after it is not followed
        rig.settle()
        rig.list.update(rig.ids.map { Rig.entry($0) } + [Rig.entry("sent", message: true), Rig.entry("answer")], opensAt: nil)
        #expect(rig.fromEnd > 50)
    }

    @Test func anotherSpaceBetweenMessagesPutsTheRowsInPlaceAtOnce() {
        let rig = Rig(40)
        rig.list.geometry.gap = 30
        rig.list.arrange()
        #expect(rig.isWhole && abs(rig.fromEnd) < 1)
    }

    @Test func aSessionOpensAgainWhereItWasLeft() throws {
        let rig = Rig(200)
        rig.scroll(by: -4000)
        rig.settle()
        let place = try #require(rig.place)
        let again = Rig(200, opensAt: place)
        #expect(abs(try #require(again.seen(place.row)) - place.distance) < 1 && again.isWhole && again.list.isAtEnd == false)
        // a row that is not there any more is no place
        #expect(abs(Rig(200, opensAt: FeedPlace(row: "gone", distance: 0)).fromEnd) < 1)
    }

    @Test func anotherWidthMeasuresTheRowsAgainAndKeepsThePersonsRow() throws {
        let rig = Rig(100)
        rig.scroll(by: -3000)
        rig.settle()
        let held = try #require(rig.list.held)
        for id in rig.ids { rig.heights.of[id] = (rig.heights.of[id] ?? 0) + 25 }
        rig.list.frame.size.width = 420
        rig.settle()
        #expect(abs(try #require(rig.seen(held.row)) - held.distance) < 1 && rig.isWhole)
    }

    @Test(displayAwake) func goingToARowOrToTheEndArrivesWhereItIsThoughTheRowsOnTheWayWereNeverMeasured() throws {
        let rig = Rig(500)
        rig.window.orderBack(nil)
        defer { rig.window.close() }
        func arrive() {
            let until = Date().addingTimeInterval(2)
            while let glide = rig.list.glide, Date() < until {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
                glide.step()
            }
        }
        rig.list.go(to: .top("r100"))
        arrive()
        #expect(abs(try #require(rig.seen("r100")) - 16) < 1 && rig.isWhole && rig.list.follow.following == false)
        rig.list.go(to: .end)
        arrive()
        #expect(abs(rig.fromEnd) < 1 && rig.list.follow.following && rig.list.glide == nil)
    }

    /// Past the moment in which a feed is still opening.
    private func opened(_ count: Int) -> Rig {
        let rig = Rig(count)
        RunLoop.main.run(until: Date().addingTimeInterval(0.45))
        return rig
    }

    @Test func whatFloatsOverTheEndMovesNothingAndTheNextOutputIsSeenAboveIt() throws {
        let rig = opened(80)
        let was = try #require(rig.seen("r79"))
        rig.list.leave(room: 90)
        rig.settle()
        #expect(abs(try #require(rig.seen("r79")) - was) < 1 && rig.list.isAtEnd && rig.list.follow.following)
        // it grows, and the rows far above are measured meanwhile
        rig.list.leave(room: 160)
        rig.settle()
        #expect(abs(try #require(rig.seen("r79")) - was) < 1 && abs(rig.fromEnd - 160) < 1)
        rig.ids.append("new")
        rig.show()
        #expect(abs(rig.fromEnd) < 1 && rig.list.follow.following && rig.isWhole)
        // at the very end the feed is shorter once the room goes: there is nowhere else to be
        rig.list.leave(room: 0)
        #expect(abs(rig.fromEnd) < 1 && rig.isWhole)
    }

    @Test func whatFloatsAndGoesWithNothingNewLeavesTheFeedAsItWas() throws {
        let rig = opened(80)
        let was = try #require(rig.seen("r79"))
        rig.list.leave(room: 160)
        rig.settle()
        rig.list.leave(room: 0)
        rig.settle()
        #expect(abs(try #require(rig.seen("r79")) - was) < 1 && abs(rig.fromEnd) < 1)
    }

    @Test func thePersonScrollsIntoTheRoomAndTheFeedStaysWhereTheyLeaveIt() {
        let rig = opened(80)
        rig.list.leave(room: 160)
        rig.scroll(by: 70)
        rig.settle()
        #expect(abs(rig.fromEnd - 90) < 1 && rig.list.follow.following)
        rig.scroll(by: -30)
        rig.settle()
        #expect(abs(rig.fromEnd - 120) < 1 && rig.list.follow.following == false)
    }

    @Test func theRoomMovesNothingForAPersonWhoReadsFurtherUp() throws {
        let rig = opened(80)
        rig.scroll(by: -2500)
        rig.settle()
        let row = try #require(rig.list.held?.row)
        let was = try #require(rig.seen(row))
        for room in [160, 0] as [CGFloat] {
            rig.list.leave(room: room)
            rig.settle()
            #expect(abs(try #require(rig.seen(row)) - was) < 1)
        }
    }

    @Test func theMessageBoxGrowingUnderWhatFloatsMovesTheRowsByAsMuchAndNoMore() throws {
        let rig = opened(80)
        rig.list.leave(room: 160)
        let was = try #require(rig.seen("r79"))
        rig.list.cover(top: 50, bottom: 130)
        rig.settle()
        #expect(abs(try #require(rig.seen("r79")) - was + 30) < 1)
    }

    @Test func aFeedThatOpensUnderSomethingOrGetsACardWithNewOutputEndsAboveIt() {
        let rig = Rig(80, room: 90)
        #expect(abs(rig.fromEnd) < 1)
        let live = opened(80)
        live.ids.append("call")
        live.list.update(live.ids.map { Rig.entry($0) }, opensAt: nil, approval: "a1")
        live.list.leave(room: 200)
        live.settle()
        #expect(abs(live.fromEnd) < 1 && live.isWhole)
        // a card that comes alone covers and does not move
        let alone = opened(80)
        alone.list.update(alone.ids.map { Rig.entry($0) }, opensAt: nil, approval: "a1")
        alone.list.leave(room: 200)
        alone.settle()
        #expect(abs(alone.fromEnd - 200) < 1)
    }

    @Test func aRowTheConversationDropsLeavesTheListAndItsPlace() {
        let rig = Rig(50)
        rig.ids.removeAll { $0 == "r49" || $0 == "r48" }
        rig.show()
        #expect(rig.list.hosts["r49"] == nil && abs(rig.fromEnd) < 1 && rig.isWhole)
    }

    // MARK: what is drawn on the way

    /// Runs frames for `seconds` and calls `look` after each.
    private func watch(_ rig: Rig, for seconds: Double, _ look: () -> Void) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            rig.window.contentView!.layoutSubtreeIfNeeded()
            CATransaction.flush()
            RunLoop.main.run(until: Date().addingTimeInterval(0.008))
            look()
        }
    }

    @Test(displayAwake) func rowsUnderOneThatUnfoldsStayAtItsEdge() throws {
        let rig = opened(2)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        var worst: CGFloat = 0
        var frames: Set<Int> = []
        rig.list.pressed = ("r0", CACurrentMediaTime())
        withAnimation(.smooth(duration: 0.4)) { rig.heights.unfolded["r0"] = 260 }
        watch(rig, for: 0.8) {
            guard let top = rig.drawn("r1"), let above = rig.list.hosts["r0"] else { return }
            frames.insert(Int(above.frame.height))
            worst = max(worst, abs(top - (above.frame.maxY - rig.list.offset + 12)))
        }
        // the first step slides, by as much as it grew in that frame: less than the gap, so no row is covered
        #expect(worst < rig.list.geometry.gap && frames.count > 2, "off by \(worst)")
    }

    /// A card, open, with `steps` calls: at work on the last one, or done.
    private func card(_ steps: Int, live: Bool = true) -> FeedEntry {
        let events = (1...steps).flatMap { step in
            let start = ChatEvent(id: 2 * step, at: 1000 * step, kind: "tool_start", callId: "c\(step)", tool: "Read", arg: "a\(step).ts")
            return live && step == steps ? [start] : [start, ChatEvent(id: 2 * step + 1, at: 1000 * step + 500, kind: "tool_end", callId: "c\(step)")]
        }
        guard case .tools(_, let group)? = chatFeed(events).first else { return Rig.entry("none") }
        return FeedEntry(id: "card", content: .row(FeedRowContent(row: .tools(id: "card", group), time: nil, summary: nil, pinned: false, agent: "", host: "", commands: [], offersWayOut: false, work: WorkState(live: live, waiting: false, since: 1000), forkAt: nil, mention: nil)))
    }

    // past four steps the oldest gives its place to the new one, and when the work ends all of them show
    @Test(displayAwake) func aCardThatTakesInStepsNeitherCoversTheRowUnderItNorShrinksOnTheWay() throws {
        let rig = opened(1)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        let heights = rig.heights
        rig.list.surroundings.content = { entry in
            guard case .row(let row) = entry.content, case .tools(let id, let group) = row.row else { return AnyView(TestRow(id: entry.id, heights: heights)) }
            return AnyView(ChatToolGroupView(id: id, group: group, live: row.work.live, since: 1000, flipped: .constant([id])))
        }
        rig.list.update([card(2), Rig.entry("under")], opensAt: nil)
        watch(rig, for: 0.5) {}
        for (steps, live) in [(3, true), (5, true), (6, true), (7, true), (7, false)] {
            let was = try #require(rig.list.hosts["card"]?.frame.height)
            rig.list.update([card(steps, live: live), Rig.entry("under")], opensAt: nil)
            var worst: CGFloat = 0
            var least = was
            watch(rig, for: 0.6) {
                guard let top = rig.drawn("card"), let card = rig.list.hosts["card"], let under = rig.drawn("under") else { return }
                least = min(least, card.frame.height)
                worst = max(worst, abs(top + card.frame.height + 12 - under))
            }
            // the first step slides, as in an unfold
            #expect(worst < rig.list.geometry.gap && least > was - 5, "\(steps) steps, live \(live): off by \(worst), from \(was) down to \(least)")
        }
    }

    /// The names of the views a host holds, for what a card draws only in one of its states.
    private func views(in view: NSView) -> [String] { [String(describing: type(of: view))] + view.subviews.flatMap { views(in: $0) } }

    @Test func theRunThatTakesThePlaceOfThinkingGoesOnInItsCard() async throws {
        let rig = opened(5)
        let model = ConversationModel(hosts: { _ in nil }, key: SessionKey(thisMac: "a1000000-0000-4000-8000-000000000001"))
        rig.list.surroundings.content = { entry in
            entry.isWork ? AnyView(FeedEntryView(entry: entry, model: model, cancelPreparation: {})) : AnyView(TestRow(id: entry.id, heights: rig.heights))
        }
        let thinking = FeedEntry(id: FeedItem.thinkingId, content: .row(FeedRowContent(
            row: .tools(id: FeedItem.thinkingId, ToolGroup(calls: [])), time: nil, summary: nil, pinned: false, agent: "", host: "", commands: [], offersWayOut: false, work: WorkState(live: true, waiting: false, since: 1000), forkAt: nil, mention: nil)))
        let before = rig.ids.map { Rig.entry($0) }
        rig.list.update(before + [thinking], opensAt: nil)
        rig.settle()
        let host = try #require(rig.list.hosts[FeedItem.thinkingId])
        let glow = try #require(views(in: host).first { $0.contains("Glow") })
        rig.list.update(before + [card(1, live: false), Rig.entry("answer")], opensAt: nil)
        rig.settle()
        #expect(rig.list.hosts["card"] === host && rig.list.hosts[FeedItem.thinkingId] == nil && host.superview != nil)
        // the glow is still there to fade, which a card made already ended never has
        #expect(views(in: host).contains(glow))
        #expect(rig.isWhole(but: "card") && abs(rig.fromEnd) < 1)
        // a height that comes later is the run's
        #expect(rig.list.geometry.isMeasured("card") && host.rootView.entry.id == "card")
        try await Task.sleep(for: .seconds(1))
        rig.settle()
        #expect(views(in: host).contains(glow) == false)
    }

    @Test(displayAwake) func olderRowsAreNotDrawnOverTheOneThePersonReads() throws {
        let rig = opened(20)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        // the line that says older ones are read stays at the top, and they go in under it
        let reading = FeedEntry(id: "older", content: .older(reading: true, failed: false))
        rig.heights.of["older"] = 28
        rig.list.update([reading] + rig.ids.map { Rig.entry($0) }, opensAt: nil)
        rig.scroll(by: -rig.list.offset)
        watch(rig, for: 0.4) {}
        rig.scroll(by: 20)
        rig.heights.of["history"] = 300
        rig.list.update([reading, Rig.entry("history")] + rig.ids.map { Rig.entry($0) }, opensAt: nil)
        var worst: CGFloat = 0
        watch(rig, for: 0.4) {
            guard let new = rig.drawn("history"), let read = rig.drawn("r0") else { return }
            worst = max(worst, new + 312 - read)
        }
        #expect(worst < 2, "over it by \(worst)")
    }

    @Test(displayAwake) func whatGrowsAtOnceMakesTheRowsUnderItSlide() throws {
        let rig = opened(2)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        rig.list.pressed = ("r0", CACurrentMediaTime())
        let was = try #require(rig.drawn("r1"))
        rig.heights.of["r0"] = 240
        var seen: [CGFloat] = []
        watch(rig, for: 0.4) { if let top = rig.drawn("r1") { seen.append(top - was) } }
        #expect(seen.contains { $0 > 10 && $0 < 190 } && abs((seen.last ?? 0) - 200) < 1, "\(seen)")
    }

    @Test(displayAwake) func withReduceMotionTheRowsAreWhereTheyGoAtOnce() throws {
        let rig = opened(20)
        rig.list.reducesMotion = { true }
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        rig.scroll(by: -300)
        rig.list.go(to: .end)
        #expect(rig.list.glide == nil && abs(rig.fromEnd) < 1)
        rig.ids.append("new")
        rig.heights.of["new"] = 250
        rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
        CATransaction.flush()
        for id in ["r19", "new"] {
            let host = try #require(rig.list.hosts[id])
            let drawn = try #require(rig.drawn(id))
            #expect(abs(drawn - (host.frame.minY - rig.list.offset)) < 1 && (host.layer?.presentation()?.opacity ?? 1) == 1, "\(id)")
        }
    }

    @Test(displayAwake) func aNewRowComesInUnderTheLastOneAndNotOverIt() throws {
        for height in [60, 300] as [CGFloat] {
            let rig = opened(20)
            rig.window.orderFrontRegardless()
            defer { rig.window.orderOut(nil) }
            rig.ids.append("new")
            rig.heights.of["new"] = height
            rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
            var worst: CGFloat = 0
            var faded = false
            watch(rig, for: 0.4) {
                guard let last = rig.drawn("r19"), let new = rig.drawn("new"), let host = rig.list.hosts["r19"] else { return }
                worst = max(worst, last + host.frame.height + 12 - new)
                if let shown = rig.list.hosts["new"]?.layer?.presentation()?.opacity, shown < 0.95 { faded = true }
            }
            #expect(worst < 2 && faded, "\(height): over it by \(worst), faded \(faded)")
        }
    }

    @Test(displayAwake) func aRowThatComesInWhileTheOthersStillSlideGoesWithThem() throws {
        let rig = opened(20)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        for (id, height) in [("a", 200), ("b", 120)] as [(String, CGFloat)] {
            rig.ids.append(id)
            rig.heights.of[id] = height
            rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
            if id == "a" { watch(rig, for: 0.06) {} }
        }
        var gaps: [CGFloat] = []
        watch(rig, for: 0.4) {
            guard let above = rig.drawn("a"), let new = rig.drawn("b") else { return }
            gaps.append(new - above - 212)
        }
        // never over it; their two slides end apart, which opens the space between them for a moment
        #expect((gaps.min() ?? -99) > -2 && (gaps.max() ?? 99) < 40, "\(gaps)")
    }

    @Test(displayAwake) func theRowsThatTakeThePlaceOfAnotherComeInUnderTheOneOverIt() throws {
        let rig = opened(20)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        // "Thinking" goes, and the finished work and the first lines of the answer come at once
        rig.ids = rig.ids.dropLast() + ["work", "answer"]
        rig.heights.of["work"] = 34
        rig.heights.of["answer"] = 220
        rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
        var worst: CGFloat = 0
        var frames = 0
        watch(rig, for: 0.4) {
            guard let above = rig.drawn("r18"), let height = rig.list.hosts["r18"]?.frame.height, let work = rig.drawn("work"), let answer = rig.drawn("answer") else { return }
            frames += 1
            worst = max(worst, abs(above + height + 12 - work), abs(work + 46 - answer))
        }
        #expect(worst < 2 && frames > 2, "off by \(worst)")
    }

    @Test(displayAwake) func whatComesInDuringAGlideDoesNotMakeItJump() throws {
        let rig = opened(20)
        rig.window.orderFrontRegardless()
        defer { rig.window.orderOut(nil) }
        rig.scroll(by: -300)
        watch(rig, for: 0.4) {}
        rig.list.go(to: .end)
        let before = try #require(rig.drawn("r19"))
        rig.ids.append("new")
        rig.heights.of["new"] = 250
        rig.list.update(rig.ids.map { Rig.entry($0) }, opensAt: nil)
        CATransaction.flush()
        let after = try #require(rig.drawn("r19"))
        #expect(abs(before - after) < 60)
        watch(rig, for: 0.8) {}
        #expect(abs(rig.fromEnd) < 1)
    }
}

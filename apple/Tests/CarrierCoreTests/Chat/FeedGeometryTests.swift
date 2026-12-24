import CoreGraphics
import Testing
@testable import CarrierCore

private func feed(_ heights: [String: CGFloat], ids: [String]) -> FeedGeometry {
    var made = FeedGeometry()
    made.gap = 10
    made.padding = 5
    made.set(ids: ids)
    made.measure(heights)
    return made
}

@Test func rowsStandOneUnderTheOtherAndOneNotMeasuredIsAsTallAsTheMeanOfTheOthers() {
    let made = feed(["a": 100, "b": 50], ids: ["a", "b", "c"])
    #expect(made.top(of: "a") == 5 && made.top(of: "b") == 115 && made.top(of: "c") == 175)
    #expect(made.height(of: "c") == 75 && made.total == 255 && made.isMeasured("c") == false)
    #expect(made.rows(from: 0, to: 110) == 0..<1 && made.rows(from: 105, to: 176) == 1..<3 && made.rows(from: 900, to: 950).isEmpty)
}

@Test func theRowThePersonReadsIsFoundAgainWhenOlderOnesGoInOnTopAndWhenOneAboveIsMeasured() throws {
    var made = feed(["a": 100, "b": 50, "c": 80], ids: ["a", "b", "c"])
    let place = try #require(made.place(at: 130, to: 300))
    #expect(place == FeedPlace(row: "b", distance: -15))
    made.set(ids: ["x", "y", "a", "b", "c"])
    made.measure(["x": 300, "y": 20])
    #expect(made.offset(for: place) == CGFloat(470))
    made.set(ids: ["a", "c"])
    #expect(made.offset(for: place) == nil)
}

@Test func theRowToKeepIsTheFirstOneWhoseHeightIsKnownAndNeverOneThatComesAndGoes() {
    var made = feed(["a": 100, "b": 50, "c": 80], ids: ["a", "b", "c"])
    made.forgetHeight(of: "a")
    #expect(made.place(at: 20, to: 300)?.row == "b" && made.height(of: "a") == 100)
    #expect(made.place(at: 20, to: 300, keeping: { $0 != "b" })?.row == "c")
    made.forgetHeights()
    #expect(made.place(at: 20, to: 300)?.row == "a")
}

@Test func measuringSaysWhetherAnythingMoved() {
    var made = feed(["a": 100], ids: ["a"])
    #expect(made.measure(["a": 100.2]) == false && made.measure(["gone": 40]) == false && made.measure(["a": 120]))
    made.forgetHeights()
    #expect(made.measure(["a": 120]) == false && made.isMeasured("a"))
}

@Test func theFeedFollowsItsEndUntilThePersonGoesUpAndAgainWhenTheyComeBackToIt() {
    var follow = FeedFollow()
    follow.moved(from: 1000, to: 990, end: 1000)
    #expect(follow.following == false)
    // near the end but going up is still leaving it
    follow.moved(from: 985, to: 980, end: 1000)
    #expect(follow.following == false)
    follow.moved(from: 900, to: 980, end: 1000)
    #expect(follow.following)
    // the bounce past the end comes back by itself: nobody left
    follow.moved(from: 1030, to: 1010, end: 1000)
    #expect(follow.following)
}

@Test func theRoomForWhatFloatsOverTheEndIsNotNeededToBeAtIt() {
    var follow = FeedFollow(following: false)
    follow.moved(from: 850, to: 880, end: 1000, room: 100)
    #expect(follow.following)
    // going up inside the room is still leaving the end
    follow.moved(from: 950, to: 940, end: 1000, room: 100)
    #expect(follow.following == false)
}

@Test func aFeedStandsStillUntilSomethingAtItsEndChangesAndNotForWhatIsAbove() throws {
    var made = feed(["a": 100, "b": 50, "c": 80], ids: ["a", "b", "c"])
    let still = try #require(FeedStill(row: "b", lift: 0, in: made))
    made.set(ids: ["older", "a", "b", "c"])
    made.measure(["older": 300, "a": 140])
    #expect(still.holds(in: made))
    made.measure(["c": 90])
    #expect(still.holds(in: made) == false)
    made.set(ids: ["a"])
    #expect(still.holds(in: made) == false && FeedStill(row: "gone", lift: 0, in: made) == nil)
}

@Test func olderRowsAreReadFurtherAheadTheFasterThePersonGoesUpAndNeverWithoutLimit() {
    #expect(olderReach(pane: 400, speed: 0) == 700 && olderReach(pane: 800, speed: 0) == 1000)
    #expect(olderReach(pane: 800, speed: 1000) == 1600 && olderReach(pane: 800, speed: 100_000) == 2400)
}

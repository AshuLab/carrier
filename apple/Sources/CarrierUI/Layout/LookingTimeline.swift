import SwiftUI
import CarrierCore

/// A `TimelineView` that ticks every `period` seconds while someone can see the window and not at all while nobody can: the clocks of "Working
/// for 1m 23s" and the like have nothing to show a hidden window. Outside the window (Settings' previews) nobody says who looks, and it ticks.
public struct TickingTimeline<Content: View>: View {
    let every: TimeInterval
    @ViewBuilder let content: (TimelineViewDefaultContext) -> Content

    public init(every: TimeInterval, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) { self.every = every; self.content = content }
    @Environment(Viewing.self) private var viewing: Viewing?

    public var body: some View {
        TimelineView(LookingSchedule(period: every, paused: viewing?.animates == false), content: content)
    }
}

/// A `TimelineView` for an animation that SwiftUI must compute each frame (one that follows live values): at most 30 frames a second, and none while nobody
/// can see the window. A motion that only repeats is a Core Animation layer instead (`LoopHostView`), which costs nothing per frame.
public struct MovingTimeline<Content: View>: View {
    @ViewBuilder let content: (TimelineViewDefaultContext) -> Content

    public init(@ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) { self.content = content }
    @Environment(Viewing.self) private var viewing: Viewing?

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: viewing?.animates == false), content: content)
    }
}

/// Ticks every `period` seconds from the start, or only the start while `paused`.
public struct LookingSchedule: TimelineSchedule {
    let period: TimeInterval
    let paused: Bool

    public init(period: TimeInterval, paused: Bool) { self.period = period; self.paused = paused }

    public func entries(from start: Date, mode: TimelineScheduleMode) -> Entries { Entries(pending: start, period: period, paused: paused) }

    public struct Entries: Sequence, IteratorProtocol {
        var pending: Date?
        let period: TimeInterval
        let paused: Bool

        public mutating func next() -> Date? {
            guard let current = pending else { return nil }
            pending = paused ? nil : current.addingTimeInterval(period)
            return current
        }
    }
}

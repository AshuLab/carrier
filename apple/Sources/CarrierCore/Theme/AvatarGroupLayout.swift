import Foundation

/// How many avatars of a group are drawn and how many are left for its "+n": the first `max` of them, unless there is only one more, which would take the
/// same room as the "+1" that stands for it, so it is drawn instead.
public struct AvatarGroupLayout: Equatable, Sendable {
    public let shown: Int
    public let hidden: Int

    public init(count: Int, max: Int) {
        let room = Swift.max(max, 1), total = Swift.max(count, 0)
        shown = total <= room + 1 ? total : room
        hidden = total - shown
    }
}

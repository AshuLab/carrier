import Foundation

/// A block's header line in the carrier style, as in Warp:
/// `v26.12.0 ~/DG-Projects/activity-craft git:(release/2.12.1) ± 0 04:28 pm (0.054s)`.
/// The pieces follow `input.chips` (the same list and order as the chips over the command line), from the context
/// the command started in; the duration comes last.
enum BlockHeaderText {
    static func line(for block: CommandBlock, chips: [ContextChip], showDuration: Bool) -> String {
        let context = block.context
        var parts: [String] = []
        for chip in chips {
            switch chip {
            case .nodeVersion: if let node = context?.prompt.nodeVersion { parts.append(node) }
            case .directory: if let folder = context?.directory { parts.append(abbreviatedPath(folder)) }
            case .gitBranch: if let git = context?.prompt.git { parts.append("git:(\(git.branch))") }
            case .gitChanges: if let git = context?.prompt.git { parts.append("± \(git.changes)") }
            case .time: parts.append(block.startedAt.formatted(date: .omitted, time: .shortened).lowercased())
            }
        }
        if showDuration, let duration = block.duration { parts.append("(\(format(duration)))") }
        return parts.joined(separator: " ")
    }

    /// `0.054s` under a minute, `2m 03s` above, as Warp writes it.
    static func format(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return String(format: "%.3fs", seconds) }
        let whole = Int(seconds)
        return whole >= 3600
            ? String(format: "%dh %02dm", whole / 3600, whole % 3600 / 60)
            : String(format: "%dm %02ds", whole / 60, whole % 60)
    }
}

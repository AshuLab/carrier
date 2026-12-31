import CarrierCore
import CarrierUI
import SwiftUI

/// The epic's repository ("owner/name"), so a pull request chip can open GitHub; without it the chip is a label. Set once on the view
/// that holds the transcript.
private struct EpicRepoKey: EnvironmentKey { static let defaultValue: String? = nil }

extension EnvironmentValues {
    var epicRepo: String? {
        get { self[EpicRepoKey.self] }
        set { self[EpicRepoKey.self] = newValue }
    }
}

/// The card of a slice in an epic's transcript, which opens the subagent's view.
struct SliceCardView: View {
    /// The subagent of the slice.
    let lane: LaneSection
    @Environment(\.epicRepo) private var repo
    @Environment(\.openSubagent) private var open

    var body: some View {
        let row = sliceCard(lane: lane)
        SliceCardRowView(row: row, prURL: prURL(row), open: { open?(lane.id) })
    }

    private func prURL(_ row: SliceCardRow) -> String? {
        guard let repo, let number = row.prNumber else { return nil }
        return "https://github.com/\(repo)/pull/\(number)"
    }
}

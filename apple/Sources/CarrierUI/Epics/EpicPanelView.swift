import CarrierCore
import SwiftUI

/// The side of an epic that is GitHub's: how it is on GitHub now (`epicPanel` decides every word).
public struct EpicPanelView: View {
    let panel: EpicPanel

    public init(panel: EpicPanel) { self.panel = panel }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s22) {
                section(Copy.epicsPanelPullRequest(), panel.state) {
                    OverviewCard {
                        if let line = panel.line { Text(line).foregroundStyle(.secondary).padding(.vertical, Tokens.Space.s12) }
                        ForEach(panel.pullRequest.indices, id: \.self) { PanelRow(row: panel.pullRequest[$0]) }
                    }
                }
                // with more than the engine reads, none among those read does not mean none
                if panel.comments.isEmpty == false || panel.partial {
                    section(Copy.epicsPanelComments(), panel.comments.isEmpty ? nil : "\(panel.comments.count)") {
                        if panel.comments.isEmpty == false {
                            OverviewCard { ForEach(panel.comments.indices, id: \.self) { PanelRow(row: panel.comments[$0]) } }
                        }
                        if panel.partial { Text(Copy.epicsPanelCommentsPartial()).font(.caption).foregroundStyle(.secondary) }
                    }
                }
                if let slices = panel.slices {
                    section(Copy.epicsPanelSlices(), Copy.epicsPanelOf(done: slices.done, total: slices.total)) {
                        SegmentedProgress(done: slices.done, total: slices.total, current: slices.rows.contains { $0.mark == .running } ? .blue : nil)
                        if slices.rows.isEmpty == false {
                            OverviewCard { ForEach(slices.rows.indices, id: \.self) { PanelRow(row: slices.rows[$0]) } }
                        }
                    }
                }
                if let read = panel.read { Text(read).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(Tokens.Space.s14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func section<Content: View>(_ title: String, _ detail: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: Tokens.Space.s8)
                if let detail { Text(detail).font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
            }
            content()
        }
    }
}

private struct PanelRow: View {
    let row: EpicPanel.Row
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let link = row.url.flatMap(browserURL) {
            Button { openURL(link) } label: { content(link: true) }.buttonStyle(.plain).help(link.absoluteString)
        } else {
            content(link: false).accessibilityElement(children: .combine)
        }
    }

    private func content(link: Bool) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            if let mark = row.mark { glyph(mark).frame(width: 18, height: 18).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                Text(row.title).lineLimit(2)
                if let detail = row.detail { Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2).truncationMode(.middle) }
            }
            Spacer(minLength: Tokens.Space.s6)
            if let value = row.value { Text(value).font(.callout.monospacedDigit()).foregroundStyle(.secondary) }
            if link { Glyph(.arrowUpRight, size: 11).foregroundStyle(.secondary).accessibilityHidden(true) }
        }
        .padding(.vertical, Tokens.Space.s10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private func glyph(_ mark: EpicPanel.Mark) -> some View {
        switch mark {
        case .good: Disc(color: .green, mark: "✓")
        case .bad: Disc(color: .red, mark: "✕", shape: .problem)
        case .running: SpinningRing(diameter: 18, lineWidth: 2.5, color: .systemBlue)
        case .waiting: Circle().strokeBorder(Color.secondary.opacity(0.6), lineWidth: 2)
        }
    }
}

import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

/// The Carrier home's Your turn and Ready for test sections; a thin mapping of `yourTurn(_:)`. Clicking a row selects the epic.
struct YourTurnView: View {
    private let timeChanges = TimeFormatChanges()
    let snapshot: PanelSnapshot
    var title = Copy.epicsYourTurn()
    @Binding var selection: Selection
    /// The running engine's; nil for a kept snapshot.
    var epics: EpicStore?

    var body: some View {
        let all = yourTurn(snapshot, canAnswer: epics?.canAnswer ?? false, quota: epics?.quota ?? QuotaCan())
        let items = all.filter { $0.kind != .ready }
        let ready = all.filter { $0.kind == .ready }
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            OverviewTitle(title: title, detail: items.isEmpty ? nil : Copy.epicsItems(count: items.count))
            OverviewCard {
                if items.isEmpty {
                    EmptyStateView(state: .nothingNeedsYou).frame(minHeight: 170)
                } else {
                    ForEach(items.indices, id: \.self) { row(items[$0]) }
                }
            }
        }
        if ready.isEmpty == false {
            VStack(alignment: .leading, spacing: Tokens.Space.s8) {
                OverviewTitle(title: Copy.sidebarGroupReadyForTest(), detail: Copy.epicsItems(count: ready.count))
                OverviewCard {
                    ForEach(ready.indices, id: \.self) { row(ready[$0]) }
                }
            }
        }
    }

    private func row(_ item: YourTurnItem) -> some View {
        OverviewLinkRow(action: item.selection.map { target in { selection = target } }) {
            Glyph(item.kind == .ready ? .check : .exclamation, size: 11, bold: true)
                .foregroundStyle(item.kind == .ready || item.attention == .error ? Color.white : .onAttention)
                .frame(width: 22, height: 22)
                .background(Circle().fill(item.kind == .ready ? Color.green : item.attention == .error ? Color.red : Color.attention))
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(item.title).fontWeight(.semibold)
                // wraps to two lines instead of being cut when the buttons need room
                Text(item.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            OpenLink(title: Copy.epicsOpenIssue(), url: item.issueLink, about: item.title)
            if let action = item.action, let target = item.selection {
                Button(action) {
                    if item.focuses, case .epic(let repo, let issue) = target { EpicAnswers.standard.askFocus(EpicRef(repo: repo, issue: issue)) }
                    selection = target
                }
                .buttonStyle(.carrier())
                .accessibilityLabel(Text(verbatim: "\(action), \(item.title)"))
            }
        }
    }
}

/// Opens a web link in the default browser; absent when there is none.
private struct OpenLink: View {
    let title: String
    let url: URL?
    let about: String

    var body: some View {
        if let url {
            Button(title) { NSWorkspace.shared.open(url) }.buttonStyle(.carrier()).accessibilityLabel(Text(verbatim: "\(title), \(about)"))
        }
    }
}

import CarrierCore
import CarrierUI
import SwiftUI

/// The list opened by the header's Provider runs button and by its Sessions button, under it: "Running · N" first (rows tinted with the accent; a run that waits for the
/// person says so) and "Finished · N" below, dimmed, each row the account's mark, the title or task and the state, with a chevron that opens it. It lists what the open chat
/// handed over and nothing else; there is no Stop or Clear, because the state is the host's. The list scrolls within the window.
struct HandedOverListPopover: View {
    let list: HandedOverList
    /// What VoiceOver says of the list, and of a row's chevron.
    let spoken: String
    let opens: String
    let host: String
    let select: (HandedOver) -> Void
    @Environment(\.windowSize) private var windowSize

    static let width: CGFloat = 480
    private static let maxHeight: CGFloat = 400

    private var height: CGFloat {
        let lines = CGFloat((list.running.isEmpty ? 0 : 1) + (list.finished.isEmpty ? 0 : 1)) * 28
        let rows = CGFloat(list.items.count) * 30 + CGFloat(max(0, list.items.count - 1)) * Tokens.Space.s2
        return min(rows + lines + Tokens.Space.s8 * 2, Self.maxHeight, max(120, windowSize.height - 120))
    }

    var body: some View {
        let running = list.running
        let finished = list.finished
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                if running.isEmpty == false {
                    BackgroundSectionLine(title: Copy.chatSectionRunning(count: running.count), running: true)
                    ForEach(running, id: \.rowId) { row($0) }
                }
                if finished.isEmpty == false {
                    BackgroundSectionLine(title: Copy.chatSectionFinished(count: finished.count), running: false)
                    ForEach(finished, id: \.rowId) { row($0) }
                }
            }
            .padding(Tokens.Space.s8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: Self.width, height: height)
        .accessibilityLabel(spoken)
    }

    private func row(_ item: HandedOver) -> some View {
        Group {
            if HostPlace.opens(item.place) {
                HoverRow(action: { select(item) }) { _ in HandedOverLine(item: item, host: item.place?.id ?? host) }
                    .accessibilityHint(opens)
            } else {
                HandedOverLine(item: item, host: host)
            }
        }
        .background { if item.state.running { LiveRowFill() } }
    }
}

/// One 30 pt line of a handed-over list: the state's mark, the account's mark, the title or task, the state in words when the mark does not say enough, and the chevron.
private struct HandedOverLine: View {
    let item: HandedOver
    let host: String

    private var lead: FoldStatus {
        switch item.state {
        case .working: .running
        case .needsYou: .waiting
        case .done: .done
        case .failed: .failed
        case .interrupted: .stopped
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            FoldStatusMark(status: lead)
            HandedOverMark(item: item, host: host, size: 12)
            Text(item.title.isEmpty ? Copy.chatReferenceUntitled() : item.title).scaledFont(12.5, weight: item.state.running ? .bold : .semibold).foregroundStyle(item.state.running ? .primary : .secondary).lineLimit(1).truncationMode(.tail).layoutPriority(1)
            Spacer(minLength: Tokens.Space.s8)
            if let place = item.place { HostTag(place).fixedSize() }
            switch item.state {
            case .needsYou: Badge(item.state.words(), tone: .warning).fixedSize()
            case .failed: Text(item.state.words()).foregroundStyle(.red).fixedSize()
            case .interrupted: Text(item.state.words()).foregroundStyle(.secondary).fixedSize()
            default: EmptyView()
            }
            if HostPlace.opens(item.place) { CardChevron(open: false, width: 9) }
        }
        .scaledFont(12, weight: .medium)
        .padding(.horizontal, Tokens.Space.s10)
        .frame(height: 30)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.spoken(name: item.title.isEmpty ? Copy.chatReferenceUntitled() : item.title))
    }
}

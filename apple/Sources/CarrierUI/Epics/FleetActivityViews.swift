#if os(macOS) // macOS only: the Fleet activity belongs to the Mac app (docs/specs/fleet-live-activity.md)
import CarrierCore
import SwiftUI

// What the widget extension draws of the Fleet activity (`macos/Sources/FleetActivity`), each form from the value the app sent. macOS draws them over black, in a light appearance too, so the colours are the dark ones.
// The measures of the open view are the ones the person chose: docs/research/mac-live-activity-spike.md#the-open-view-the-baseline.

extension FleetActivityContent.Tone {
    /// `stale`: there has been no news for so long that it is no longer a fact.
    func color(stale: Bool) -> Color {
        if stale { return .fleetActivityQuiet }
        return switch self {
        case .working: Color(RGBA(hex: Tokens.Status.working.dark))
        case .needsYou: Color(RGBA(hex: Tokens.Status.attention.dark))
        case .failed: Color(RGBA(hex: Tokens.Status.failed.dark))
        case .ready: Color(RGBA(hex: Tokens.Status.done.dark))
        case .waiting: .fleetActivityQuiet
        }
    }
}

extension Color {
    fileprivate static let fleetActivityQuiet = Color.white.opacity(0.55)
}

/// The mark of Carrier as the activity wears it: drawn to a bitmap first, because macOS keeps an SVG of an activity's view as a filled box.
public struct FleetActivityMark: View {
    private let height: CGFloat

    public init(height: CGFloat = 11) { self.height = height }

    /// Four times the tallest it is drawn at, so it is sharp on any screen.
    static let drawn: NSImage = {
        let mark = BrandLogo.mark
        guard mark.size.height > 0 else { return mark }
        let size = NSSize(width: (44 * mark.size.width / mark.size.height).rounded(), height: 44)
        var rect = NSRect(origin: .zero, size: size)
        return mark.cgImage(forProposedRect: &rect, context: nil, hints: nil).map { NSImage(cgImage: $0, size: size) } ?? mark
    }()

    public var body: some View {
        Image(nsImage: Self.drawn).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(height: height)
            .accessibilityLabel(Copy.appName())
    }
}

/// The step in a word, beside the camera or at the end of the open view's first row.
public struct FleetActivityStep: View {
    private let epic: FleetActivityContent.Epic
    private let stale: Bool

    public init(_ epic: FleetActivityContent.Epic, stale: Bool) { (self.epic, self.stale) = (epic, stale) }

    public var body: some View {
        Text(epic.step).scaledFont(14, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale)).lineLimit(1)
    }
}

/// Closed, before the camera: the mark, and how many epics are under way when they are several.
public struct FleetActivityLeading: View {
    private let content: FleetActivityContent

    public init(_ content: FleetActivityContent) { self.content = content }

    public var body: some View {
        HStack(spacing: Tokens.Space.s5) {
            FleetActivityMark()
            if let several = content.several {
                Text("\(several.count)").scaledFont(14, weight: .semibold).foregroundStyle(.white).lineLimit(1).accessibilityLabel(several.title)
            }
        }
    }
}

/// What is left beside another app's activity: the mark and the step's symbol, or the slices alone.
public struct FleetActivityNarrow: View {
    private let epic: FleetActivityContent.Epic
    private let stale: Bool

    public init(_ epic: FleetActivityContent.Epic, stale: Bool) { (self.epic, self.stale) = (epic, stale) }

    public var body: some View {
        Group {
            switch epic.narrow {
            case .symbol(let name):
                HStack(spacing: Tokens.Space.s2) {
                    FleetActivityMark(height: 7)
                    Image(systemName: name).scaledFont(10, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale))
                }
            case .count(let count):
                Text(count).scaledFont(12, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale))
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore).accessibilityLabel(epic.step)
    }
}

/// The open view's first row, before the camera: whose it is, or how many they are in a list of epics that go on.
public struct FleetActivityPlace: View {
    private let content: FleetActivityContent

    public init(_ content: FleetActivityContent) { self.content = content }

    public var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            FleetActivityMark()
            Text(content.place).scaledFont(14).lineLimit(1)
        }
        .foregroundStyle(Color.fleetActivityQuiet)
    }
}

/// The open view's first row, after the camera: the step of the epic the view opens with. A list has none there, since each row has its own, but for a lead that wants the person, whose words take the whole width.
public struct FleetActivityTrailing: View {
    private let content: FleetActivityContent
    private let stale: Bool

    public init(_ content: FleetActivityContent, stale: Bool) { (self.content, self.stale) = (content, stale) }

    public var body: some View {
        if content.several == nil || content.lead.tone.wantsPerson { FleetActivityStep(content.lead, stale: stale) }
    }
}

/// The open view under its first row: the one epic, or the list of several.
public struct FleetActivityBottom: View {
    private let content: FleetActivityContent
    private let stale: Bool

    public init(_ content: FleetActivityContent, stale: Bool) { (self.content, self.stale) = (content, stale) }

    public var body: some View {
        if let several = content.several { FleetActivityList(content.lead, several, stale: stale) } else { FleetActivityWords(content.lead) }
    }
}

/// Several epics, each a line with its title, cut when long, and its step, whole. A lead that wants the person has two lines: its question, or its title and why it stopped.
private struct FleetActivityList: View {
    private let lead: FleetActivityContent.Epic
    private let several: FleetActivityContent.Several
    private let stale: Bool

    init(_ lead: FleetActivityContent.Epic, _ several: FleetActivityContent.Several, stale: Bool) { (self.lead, self.several, self.stale) = (lead, several, stale) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            if lead.tone.wantsPerson {
                VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                    Text(lead.title).scaledFont(18, weight: .semibold).foregroundStyle(.white).lineLimit(lead.titleLines)
                    if lead.titleLines == 1 { Text(lead.line).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(1) }
                }
            } else {
                row(lead.title, step: lead.step, tone: lead.tone)
            }
            ForEach(Array(several.rows.enumerated()), id: \.offset) { row($1.title, step: $1.step, tone: $1.tone) }
            if let more = several.more { Text(more).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s14)
    }

    private func row(_ title: String, step: String, tone: FleetActivityContent.Tone) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s12) {
            Text(title).scaledFont(15).foregroundStyle(.white).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(step).scaledFont(14, weight: .semibold).foregroundStyle(tone.color(stale: stale)).lineLimit(1).fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The open view of one epic under its first row: the epic and what is being done, or why it stopped. A stop takes three lines at most, so that its button will fit under them.
public struct FleetActivityWords: View {
    private let epic: FleetActivityContent.Epic

    public init(_ epic: FleetActivityContent.Epic) { self.epic = epic }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s3) {
            Text(epic.title).scaledFont(18, weight: .semibold).foregroundStyle(.white).lineLimit(epic.titleLines)
            Text(epic.line).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s14)
    }
}
#endif

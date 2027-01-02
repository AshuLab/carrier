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

extension FleetActivityContent.Epic {
    /// What VoiceOver says of a form that shows only the step: whose it is too, which the screen does not. Never the question of one that asks.
    var spokenAlone: String { "\(asker ?? title), \(spoken)" }

    /// The step of the open view, which says the title by itself: with a question there, the epic is named here.
    var spokenOpen: String { asker == nil ? name : spokenAlone }
}

extension FleetActivityContent {
    /// What VoiceOver says of the closed and the narrow forms.
    func spokenAlone(stale: Bool) -> String { stale ? "\(lead.spokenAlone), \(noNews)" : lead.spokenAlone }
}

extension Color {
    fileprivate static let fleetActivityQuiet = Color.white.opacity(0.55)
    /// Over black it and the slices that are not done are 3:1 at least, which a graphic needs to be seen.
    fileprivate static let fleetActivityToCome = Color.white.opacity(0.38)
}

/// The mark of Carrier as the activity wears it: drawn to a bitmap first, because macOS keeps an SVG of an activity's view as a filled box.
struct FleetActivityMark: View {
    private let height: CGFloat

    init(height: CGFloat = 11) { self.height = height }

    /// Four times the tallest it is drawn at, so it is sharp on any screen.
    static let drawn: NSImage = {
        let mark = BrandLogo.mark
        guard mark.size.height > 0 else { return mark }
        let size = NSSize(width: (44 * mark.size.width / mark.size.height).rounded(), height: 44)
        var rect = NSRect(origin: .zero, size: size)
        return mark.cgImage(forProposedRect: &rect, context: nil, hints: nil).map { NSImage(cgImage: $0, size: size) } ?? mark
    }()

    var body: some View {
        Image(nsImage: Self.drawn).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(height: height)
            .accessibilityLabel(Copy.appName())
    }
}

/// The step in a word, beside the camera or at the end of the open view's first row.
public struct FleetActivityStep: View {
    private let content: FleetActivityContent
    private let stale: Bool

    public init(_ content: FleetActivityContent, stale: Bool) { (self.content, self.stale) = (content, stale) }

    public var body: some View {
        let epic = content.lead
        Text(epic.step).scaledFont(14, weight: .semibold).foregroundStyle(epic.tone.color(stale: stale)).lineLimit(1)
            .accessibilityLabel(content.spokenAlone(stale: stale))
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
    private let content: FleetActivityContent
    private let stale: Bool

    public init(_ content: FleetActivityContent, stale: Bool) { (self.content, self.stale) = (content, stale) }

    public var body: some View {
        let epic = content.lead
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
        .accessibilityElement(children: .ignore).accessibilityLabel(content.spokenAlone(stale: stale))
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

/// The open view's first row, after the camera: the step of the epic the view opens with. A list has none there, since each row has its own.
public struct FleetActivityTrailing: View {
    private let content: FleetActivityContent
    private let stale: Bool

    public init(_ content: FleetActivityContent, stale: Bool) { (self.content, self.stale) = (content, stale) }

    public var body: some View {
        if content.several == nil || content.lead.button != nil { FleetActivityStep(content, stale: stale).accessibilityLabel(content.lead.spokenOpen) }
    }
}

/// The open view under its first row: the one epic, or the list of several. A lead with a button takes the place of the list.
public struct FleetActivityBottom: View {
    private let content: FleetActivityContent
    private let stale: Bool
    private let scheme: String

    /// `scheme`: the one of the app's addresses, which the extension knows by its own identifier.
    public init(_ content: FleetActivityContent, stale: Bool, scheme: String = FleetAddress.scheme(ofBundle: Bundle.main.bundleIdentifier)) { (self.content, self.stale, self.scheme) = (content, stale, scheme) }

    public var body: some View {
        if let several = content.several, content.lead.button == nil {
            FleetActivityList(content.lead, several, noNews: stale ? content.noNews : nil)
        } else {
            FleetActivityWords(content.lead, more: content.several?.more, noNews: stale ? content.noNews : nil, scheme: scheme)
        }
    }
}

/// Several epics, each a line with its title, cut when long, and its step, whole. Once old, what says so takes the place of how many more there are.
private struct FleetActivityList: View {
    private let lead: FleetActivityContent.Epic
    private let several: FleetActivityContent.Several
    /// nil until it is old.
    private let noNews: String?

    init(_ lead: FleetActivityContent.Epic, _ several: FleetActivityContent.Several, noNews: String?) { (self.lead, self.several, self.noNews) = (lead, several, noNews) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s8) {
            row(lead.title, step: lead.rowStep, tone: lead.tone, spoken: lead.spoken)
            ForEach(Array(several.rows.enumerated()), id: \.offset) { row($1.title, step: $1.step, tone: $1.tone, spoken: $1.spoken) }
            if let last = noNews ?? several.more { Text(last).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s14)
    }

    private func row(_ title: String, step: String, tone: FleetActivityContent.Tone, spoken: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s12) {
            Text(title).scaledFont(15).foregroundStyle(.white).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Text(step).scaledFont(14, weight: .semibold).foregroundStyle(tone.color(stale: noNews != nil)).lineLimit(1).fixedSize().accessibilityLabel(spoken)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The open view of one epic under its first row: the epic and what is being done, or why it stopped and the button to go to it, which with several are led by it.
/// One that runs has its steps where the others have the button, and the time in the current one under the name of the step.
/// Once old, what says so takes the place of the line, and neither the time, which the system would go on counting, nor how many more there are is drawn.
/// With a button the words take three lines at most, how many more there are included, which keeps the view in the height macOS gives.
struct FleetActivityWords: View {
    private let epic: FleetActivityContent.Epic
    private let more: String?
    /// nil until it is old.
    private let noNews: String?
    private let scheme: String

    init(_ epic: FleetActivityContent.Epic, more: String?, noNews: String?, scheme: String) { (self.epic, self.more, self.noNews, self.scheme) = (epic, noNews == nil ? more : nil, noNews, scheme) }

    private var stale: Bool { noNews != nil }

    /// How many lines the line may take: with others behind, a question leaves it none.
    private var lines: Int { epic.button == nil ? 2 : 3 - epic.titleLines - (more == nil ? 0 : 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s14) {
            VStack(alignment: .leading, spacing: Tokens.Space.s3) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s8) {
                    Text(epic.title).scaledFont(18, weight: .semibold).foregroundStyle(.white).lineLimit(epic.titleLines).frame(maxWidth: .infinity, alignment: .leading)
                    if let steps = epic.steps, stale == false { FleetActivityTime(since: steps.since) }
                }
                // the bar says the slices too
                if lines > 0 { Text(noNews ?? epic.line).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(lines).accessibilityHidden(epic.steps?.slices != nil && stale == false) }
                if let more { Text(more).scaledFont(15).foregroundStyle(Color.fleetActivityQuiet).lineLimit(1) }
            }
            if let button = epic.button, let address = button.address.url(scheme: scheme) {
                Link(destination: address) {
                    Text(button.title).scaledFont(16, weight: .semibold).foregroundStyle(.black).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: 36)
                        .background(epic.tone.color(stale: stale), in: Capsule())
                }
            } else if let steps = epic.steps {
                FleetActivityBar(steps, tone: epic.tone, stale: stale).accessibilityElement(children: .ignore).accessibilityLabel(epic.spoken)
            }
        }
        .accessibilityElement(children: epic.button == nil ? .combine : .contain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Tokens.Space.s20).padding(.bottom, Tokens.Space.s14)
    }
}

/// How long the epic has been in its step. The system counts it: nobody sends the next second.
private struct FleetActivityTime: View {
    let since: Date

    var body: some View {
        // the system gives a timer all the width there is, so it gets the one of its longest text; one of ten hours or more is drawn a little smaller
        text("0:00:00").hidden().overlay(alignment: .trailing) { text("\(since, style: .timer)").multilineTextAlignment(.trailing).minimumScaleFactor(0.8) }
    }

    private func text(_ words: LocalizedStringKey) -> some View { Text(words).scaledFont(14).monospacedDigit().foregroundStyle(Color.fleetActivityQuiet).lineLimit(1) }
}

/// The steps of an epic that runs, with no names: the done ones, the current one, wider and cut in its slices, and the ones to come.
struct FleetActivityBar: View {
    private let steps: FleetActivityContent.Steps
    private let tone: FleetActivityContent.Tone
    private let stale: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor

    init(_ steps: FleetActivityContent.Steps, tone: FleetActivityContent.Tone, stale: Bool) { (self.steps, self.tone, self.stale) = (steps, tone, stale) }

    /// The widths of a bar `width` wide: a step is 20 and its gap 5, and both shrink when a long run of reviews would leave the current one less than 60.
    struct Widths: Equatable {
        var step: CGFloat
        var gap: CGFloat
        var current: CGFloat
        /// 0 for slices so many that they could not be told apart: they are one piece then, filled as far as they are done.
        var slice: CGFloat = 0

        init(_ steps: FleetActivityContent.Steps, width: CGFloat) {
            let others = CGFloat(steps.done + steps.toCome)
            let each = others == 0 ? 0 : min(25, max(0, width - 60) / others)
            (step, gap, current) = (each * 0.8, each * 0.2, width - each * others)
            guard let slices = steps.slices else { return }
            let slice = (current - FleetActivityBar.cut * CGFloat(slices.total - 1)) / CGFloat(slices.total)
            if slice >= 3 { self.slice = slice }
        }
    }

    private static let cut: CGFloat = 2
    private var byShape: Bool { steps.byShape || withoutColor }

    var body: some View {
        GeometryReader { room in
            let widths = Widths(steps, width: room.size.width)
            HStack(spacing: widths.gap) {
                ForEach(0..<steps.done, id: \.self) { _ in
                    Capsule().fill(FleetActivityContent.Tone.ready.color(stale: stale)).frame(width: widths.step)
                }
                current(widths).frame(width: widths.current).clipShape(Capsule())
                    .overlay { if byShape { Capsule().strokeBorder(color, lineWidth: 1.5) } }
                ForEach(0..<steps.toCome, id: \.self) { _ in
                    Capsule().strokeBorder(Color.fleetActivityQuiet, lineWidth: byShape ? 1.5 : 0).background(byShape ? .clear : Color.fleetActivityToCome, in: Capsule()).frame(width: widths.step)
                }
            }
        }
        .frame(height: 8)
    }

    private var color: Color { tone.color(stale: stale) }
    /// A slice that is not done; by shape it is empty.
    private var left: Color { byShape ? .clear : stale ? .fleetActivityToCome : color.opacity(0.55) }

    @ViewBuilder private func current(_ widths: Widths) -> some View {
        if let slices = steps.slices {
            if widths.slice > 0 {
                HStack(spacing: Self.cut) {
                    ForEach(0..<slices.total, id: \.self) { index in
                        Rectangle().fill(index < slices.done ? color : left).overlay { if byShape { Rectangle().strokeBorder(color, lineWidth: 1) } }
                    }
                }
            } else {
                left.overlay(alignment: .leading) { color.frame(width: widths.current * CGFloat(slices.done) / CGFloat(slices.total)) }
            }
        } else {
            color
        }
    }
}
#endif

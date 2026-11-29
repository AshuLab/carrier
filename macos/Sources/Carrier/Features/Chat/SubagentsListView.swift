import CarrierCore
import CarrierUI
import SwiftUI

/// The list opened by the header's Subagents button: running launches first and finished launches below, most recent first,
/// each under a line with its age and count (except a lone running launch, which shows none above it), with nested
/// subagents indented under their launcher with a guide. Every launch stays open and the list scrolls within the window.
struct SubagentsListPopover: View {
    let list: SubagentsList
    /// The time the timers and launch age labels read instead of the clock; a test sets it.
    var clock: Date?
    /// Explicit height cap when passed by the toolbar or a test; otherwise bounded by `maxHeight` and `windowSize`.
    var maxHeight: CGFloat?
    let select: (String) -> Void
    @State private var contentHeight: CGFloat = 0
    @Environment(\.windowSize) private var windowSize

    static let width: CGFloat = 600
    static let maxHeight: CGFloat = 400

    /// Maximum popover height that fits inside `windowHeight` without overflowing the window.
    static func allowedHeight(windowHeight: CGFloat) -> CGFloat {
        min(maxHeight, max(120, windowHeight - 120))
    }

    private var heightCap: CGFloat {
        min(maxHeight ?? Self.maxHeight, Self.allowedHeight(windowHeight: windowSize.height))
    }

    private var estimatedHeight: CGFloat {
        let rows = CGFloat(list.allSubagents.count) * 30
        let rowGaps = CGFloat(list.launches.reduce(0) { $0 + max(0, $1.totalCount - 1) }) * Tokens.Space.s2
        let headers = CGFloat(list.launches.filter { list.showsHeader(for: $0) }.count) * 22
        let launchGaps = CGFloat(max(0, list.launches.count - 1)) * Tokens.Space.s10
        return rows + rowGaps + headers + launchGaps + Tokens.Space.s8 * 2
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                ForEach(list.launches) { launch in
                    VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                        if list.showsHeader(for: launch) {
                            LaunchHeader(launch: launch, clock: clock)
                        }
                        ForEach(launch.displayRows) { row in
                            SubagentsListRow(subagent: row.subagent, guides: row.guides, clock: clock) {
                                select(row.id)
                            }
                        }
                    }
                }
            }
            .padding(Tokens.Space.s8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: Self.width)
        .frame(height: min(contentHeight > 0 ? contentHeight : estimatedHeight, heightCap))
        .accessibilityLabel(Copy.chatSubagentsListSpoken())
    }
}

/// The line above a launch: when it ended (or that it runs) beside its subagent count, updated each minute while the list stays open.
struct LaunchHeader: View {
    let launch: SubagentLaunch
    /// Overrides the clock for deterministic tests.
    var clock: Date?

    var body: some View {
        TickingTimeline(every: 60) { context in
            let now = Int((clock ?? context.date).timeIntervalSince1970 * 1000)
            Text(launch.headerLabel(now: now))
                .scaledFont(11.5, weight: .medium)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, Tokens.Space.s10)
                .padding(.top, Tokens.Space.s4)
                .padding(.bottom, Tokens.Space.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(launch.headerSpoken(now: now))
        }
    }
}

/// One row of the Subagents list: 30 pt high with optional nesting guides and indent, spinner while running, dimmed with no tick when finished,
/// a red dot (or state mark when states are told apart by shape) when failed, and dimmed saying Stopped when stopped.
struct SubagentsListRow: View {
    let subagent: Subagent
    var guides: [Bool] = []
    var clock: Date?
    let action: () -> Void
    @Environment(\.pieceTheme) private var theme

    private var isDimmed: Bool {
        subagent.status == .completed || subagent.status == .stopped
    }

    var body: some View {
        HStack(spacing: Tokens.Space.none) {
            ForEach(Array(guides.enumerated()), id: \.offset) { index, continues in
                NestGuide(isBranch: index == guides.count - 1, continues: continues)
            }
            HoverRow(action: action) { _ in
                SubagentLine(subagent: subagent, clock: clock, showsChevron: true, dimmed: isDimmed) {
                    lead
                }
            }
            .accessibilityHint(Copy.chatSubagentOpensHint())
        }
    }

    @ViewBuilder private var lead: some View {
        switch subagent.status {
        case .running:
            SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabelColor)
        case .completed:
            Color.clear
        case .failed:
            if theme.statesByShape {
                StateMark(shape: .problem, size: 12).foregroundStyle(.red)
            } else {
                Circle().fill(Color.red).frame(width: 7, height: 7)
            }
        case .stopped:
            Glyph(.stopFilled, size: 8).foregroundStyle(.secondary)
        }
    }
}

/// The shared 30 pt subagent line: lead mark, type chip, title, current step (or Failed or Stopped; a finished one says nothing), its calls by kind, timer, and optional chevron.
/// Where the row has no room for the calls by kind beside the whole title it says "N steps" instead, and so does a subagent whose own calls
/// are not in the events (only the provider's count is).
private struct SubagentLine<Lead: View>: View {
    let subagent: Subagent
    var clock: Date?
    var showsChevron = true
    var dimmed = false
    @ViewBuilder let lead: () -> Lead

    /// The least the step of a running subagent keeps while its calls are drawn by kind, about "Using WebFetch" cut.
    private let stepRoom: CGFloat = 90

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            lead().frame(width: 16, height: 16)
            KindChipView(chip: .subagent(type: subagent.type))
            // the calls by kind take their width only when the whole title and the room for the step stay beside them
            ViewThatFits(in: .horizontal) {
                if subagent.calls.total > 0 {
                    middle(byKind: true)
                }
                middle(byKind: false)
            }
            timer
            if showsChevron { CardChevron(open: false, width: 9) }
        }
        .opacity(dimmed ? 0.55 : 1)
        .scaledFont(12, weight: .medium).monospacedDigit()
        .padding(.horizontal, Tokens.Space.s10)
        .frame(height: 30)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(subagent.spoken())
    }

    private func middle(byKind: Bool) -> some View {
        HStack(spacing: Tokens.Space.s10) {
            Text(subagent.name).scaledFont(12.5, weight: .semibold).foregroundStyle(.primary).lineLimit(1).truncationMode(.tail)
                .layoutPriority(1)
            Text(subagent.status == .completed ? "" : subagent.words()).scaledFont(12).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.tail)
                .frame(minWidth: 0, idealWidth: subagent.status == .running && byKind ? stepRoom : nil, maxWidth: .infinity, alignment: .leading)
            if byKind {
                SubagentCallCounts(subagent: subagent)
            } else {
                Text(Copy.chatSubagentSteps(count: subagent.steps)).scaledFont(12).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
            }
        }
    }

    /// Ticking while it runs, its own duration once it ended.
    @ViewBuilder private var timer: some View {
        if subagent.status == .running {
            TickingTimeline(every: 1) { context in
                time(Int((clock ?? context.date).timeIntervalSince1970 * 1000))
            }
        } else {
            time(0)
        }
    }

    private func time(_ now: Int) -> some View {
        Text(formatCallDuration(subagent.elapsedMs(now: now))).scaledFont(12).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
    }
}

/// What a subagent did, as an icon and a count per kind of call (read, search, edit, shell, other).
private struct SubagentCallCounts: View {
    let subagent: Subagent

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            ForEach(subagent.calls.kinds, id: \.kind) { part in
                HStack(spacing: Tokens.Space.s2) {
                    Glyph(part.kind.icon, size: 11).foregroundStyle(tint(part.kind))
                    Text("\(part.count)").scaledFont(12).foregroundStyle(.secondary)
                }
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func tint(_ kind: SubagentCallKind) -> Color {
        switch kind {
        case .read, .search, .edit: Color(Tokens.ToolCall.files)
        case .shell: Color(Tokens.ToolCall.shell)
        case .other: .secondary
        }
    }
}

/// One 22 × 30 pt tree-guide column aligned under the parent row's lead mark.
private struct NestGuide: View {
    let isBranch: Bool
    let continues: Bool

    private static let width: CGFloat = 22
    private static let rowHeight: CGFloat = 30
    private static let lineX: CGFloat = 18

    var body: some View {
        Canvas { context, size in
            let stroke = Path { path in
                if isBranch {
                    let midY = size.height / 2
                    path.move(to: CGPoint(x: Self.lineX, y: 0))
                    path.addLine(to: CGPoint(x: Self.lineX, y: continues ? size.height : midY))
                    path.move(to: CGPoint(x: Self.lineX, y: midY))
                    path.addLine(to: CGPoint(x: size.width, y: midY))
                } else if continues {
                    path.move(to: CGPoint(x: Self.lineX, y: 0))
                    path.addLine(to: CGPoint(x: Self.lineX, y: size.height))
                }
            }
            context.stroke(stroke, with: .color(Color.primary.opacity(0.16)), lineWidth: 1)
        }
        .frame(width: Self.width, height: Self.rowHeight)
        .accessibilityHidden(true)
    }
}

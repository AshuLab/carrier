import CarrierCore
import CarrierUI
import SwiftUI

/// The list opened by the header's Subagents button, under it: "Running · N" first (rows tinted with the accent, with Stop on hover and Stop all in the line with
/// more than one) and "Finished · N" below, dimmed, the last to end first (with Clear in the line). It lists what the open view launched and nothing nested: a
/// subagent's own are seen by opening it. The list scrolls within the window.
struct SubagentsListPopover: View {
    let list: SubagentsList
    /// The time the timers and ages read instead of the clock; a test sets it.
    var clock: Date?
    /// Explicit height cap, which a test passes; the window's own height (`windowSize`) bounds it either way.
    var maxHeight: CGFloat?
    let select: (String) -> Void
    var stopOne: (String) -> Void = { _ in }
    var stopAll: () -> Void = {}
    var clear: () -> Void = {}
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
        let lines = CGFloat((list.running.isEmpty ? 0 : 1) + (list.finished.isEmpty ? 0 : 1)) * 28
        let rows = CGFloat(list.subagents.count) * 30
        return rows + lines + CGFloat(max(0, list.subagents.count - 1)) * Tokens.Space.s2 + Tokens.Space.s8 * 2
    }

    var body: some View {
        let running = list.running
        let finished = list.finished
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                if running.isEmpty == false {
                    BackgroundSectionLine(
                        title: Copy.chatSectionRunning(count: running.count), running: true,
                        action: list.hostStops && running.count > 1 ? (Copy.chatStopAll(), nil, stopAll) : nil
                    )
                    ForEach(running) { subagent in
                        SubagentsListRow(subagent: subagent, clock: clock, stop: list.hostStops ? subagent.taskId.map { task in { stopOne(task) } } : nil) { select(subagent.id) }
                    }
                }
                if finished.isEmpty == false {
                    BackgroundSectionLine(title: Copy.chatSectionFinished(count: finished.count), running: false, action: (Copy.chatClear(), nil, clear))
                    ForEach(finished) { subagent in
                        SubagentsListRow(subagent: subagent, clock: clock) { select(subagent.id) }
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

/// One row of the Subagents list: 30 pt high, a spinner and the accent behind it while it runs (with its Stop, which shows on hover, after it), dimmed with a check and
/// how long ago it ended when it finished, a red warning triangle when it failed and a stop square when it was stopped.
struct SubagentsListRow: View {
    let subagent: Subagent
    var clock: Date?
    /// The Stop of a running row; nil when the host cannot stop it (or its `taskId` is not known).
    var stop: (() -> Void)?
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: Tokens.Space.none) {
            HoverRow(action: action) { _ in
                SubagentLine(subagent: subagent, clock: clock, showsChevron: true, dimmed: subagent.status != .running) {
                    lead
                }
            }
            .accessibilityHint(Copy.chatSubagentOpensHint())
            if subagent.status == .running, let stop {
                Button(Copy.chatStop(), action: stop).buttonStyle(NoticeActionStyle(quiet: true))
                    .help(Copy.chatStopTask(name: subagent.name)).accessibilityLabel(Copy.chatStopTask(name: subagent.name))
                    .opacity(hovered ? 1 : 0)
            }
        }
        .background { if subagent.status == .running { LiveRowFill() } }
        .onHover { hovered = $0 }
    }

    @ViewBuilder private var lead: some View {
        switch subagent.status {
        case .running: SpinningRing(diameter: 11, lineWidth: 1.5, color: .secondaryLabelColor)
        case .completed: EndedMark(kind: .completed)
        case .failed: EndedMark(kind: .failed)
        case .stopped: EndedMark(kind: .stopped)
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
            Text(subagent.name).scaledFont(12.5, weight: subagent.status == .running ? .bold : .semibold).foregroundStyle(.primary).lineLimit(1).truncationMode(.tail)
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

    /// Ticking while it runs; once it ended, its own duration and how long ago it ended.
    @ViewBuilder private var timer: some View {
        if subagent.status == .running {
            TickingTimeline(every: 1) { context in
                time(Int((clock ?? context.date).timeIntervalSince1970 * 1000))
            }
        } else {
            HStack(spacing: Tokens.Space.s8) {
                time(0)
                TickingTimeline(every: 60) { context in
                    Text(agoWords(since: subagent.endedAt ?? subagent.startedAt, now: Int((clock ?? context.date).timeIntervalSince1970 * 1000)))
                        .scaledFont(12).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
                }
            }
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

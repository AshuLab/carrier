import CarrierCore
import CarrierUI
import SwiftUI

/// The list opened by the Processes button, under it: "Running · N" first (a row for each process that runs: its command in monospace, cut in the middle because the end
/// of a command is what tells two apart, how long it has run from when the host first saw it, and its own Stop on hover, and Stop all in the line with more than one) and
/// "Ended · N" below, dimmed (the command, how it ended and how long it took, and how long ago, with Clear in the line). A host that does not list `stopTask` gets the
/// rows with no Stop at all.
struct ProcessesListPopover: View {
    let card: ProcessesCard
    /// The time the timers and ages read instead of the clock; a test sets it.
    var clock: Date?
    let stopAll: () -> Void
    let stopOne: (String) -> Void
    let clear: () -> Void

    static let width: CGFloat = 440
    private static let rowHeight: CGFloat = 30
    private static let endedRowHeight: CGFloat = 40
    private static let lineHeight: CGFloat = 28
    private static let maxHeight: CGFloat = 400
    @Environment(\.windowSize) private var windowSize

    private var height: CGFloat {
        let lines = CGFloat((card.running.isEmpty ? 0 : 1) + (card.ended.isEmpty ? 0 : 1)) * Self.lineHeight
        let rows = CGFloat(card.running.count) * Self.rowHeight + CGFloat(card.ended.count) * Self.endedRowHeight
        // never taller than the window allows, as the Subagents list is
        return min(rows + lines + Tokens.Space.s8 * 2, Self.maxHeight, max(120, windowSize.height - 120))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.s2) {
                if card.running.isEmpty == false {
                    BackgroundSectionLine(
                        title: Copy.chatSectionRunning(count: card.running.count), running: true,
                        action: card.canStop && card.running.count > 1 ? (Copy.chatStopAll(), card.stopAllHelp(), stopAll) : nil
                    )
                    ForEach(card.running, id: \.id) { process in
                        RunningProcessRow(process: process, canStop: card.canStop, clock: clock) { stopOne(process.id) }
                    }
                }
                if card.ended.isEmpty == false {
                    BackgroundSectionLine(title: Copy.chatSectionEnded(count: card.ended.count), running: false, action: (Copy.chatClear(), nil, clear))
                    ForEach(card.ended) { process in EndedProcessRow(process: process, clock: clock) }
                }
            }
            .padding(Tokens.Space.s8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: Self.width, height: height)
        .accessibilityLabel(Copy.chatProcessesListSpoken())
    }
}

struct RunningProcessRow: View {
    let process: CarrierCore.BackgroundTask
    let canStop: Bool
    var clock: Date?
    let stop: () -> Void
    @State private var hovered = false

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            PulsingDot().frame(width: 16)
            Text(process.name).scaledFont(11.5, weight: .semibold, design: .monospaced).lineLimit(1).truncationMode(.middle).help(process.name)
            Spacer(minLength: Tokens.Space.s8)
            if let started = process.startedAt {
                TickingTimeline(every: 1) { context in
                    Text(workingElapsed(Int((clock ?? context.date).timeIntervalSince(started)))).scaledFont(11.5).monospacedDigit().foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            if canStop {
                Button(Copy.chatStop(), action: stop).buttonStyle(NoticeActionStyle(quiet: true))
                    .help(Copy.chatStopTask(name: process.name)).accessibilityLabel(Copy.chatStopTask(name: process.name))
                    .opacity(hovered ? 1 : 0)
            }
        }
        .padding(.horizontal, Tokens.Space.s10)
        .frame(height: 30)
        .background(LiveRowFill())
        .onHover { hovered = $0 }
        .accessibilityElement(children: .contain)
    }
}

struct EndedProcessRow: View {
    let process: EndedProcess
    var clock: Date?

    private var kind: EndedMark.Kind {
        switch process.outcome {
        case .completed: .completed
        case .failed: .failed
        case .stopped: .stopped
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            EndedMark(kind: kind).frame(width: 16)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(process.command).scaledFont(11.5, design: .monospaced).lineLimit(1).truncationMode(.middle).help(process.command)
                Text("\(process.outcome.words()) · \(formatCallDuration(process.durationMs))").scaledFont(11).foregroundStyle(.tertiary).lineLimit(1)
            }
            Spacer(minLength: Tokens.Space.s8)
            TickingTimeline(every: 60) { context in
                Text(process.ago(now: Int((clock ?? context.date).timeIntervalSince1970 * 1000))).scaledFont(11.5).foregroundStyle(.tertiary).lineLimit(1)
            }
            .fixedSize()
        }
        .padding(.horizontal, Tokens.Space.s10)
        .frame(height: 40)
        .opacity(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(process.spoken())
    }
}

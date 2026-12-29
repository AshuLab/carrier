import CarrierCore
import CarrierUI
import SwiftUI

/// A page of a chat's background work, pushed over the chat from a segment of its capsule: the kind's name as a large title with "<chat> · N running" under it, then what the Mac's lists say. "Running · N" comes first (Stop all at its end with more than one, the rows tinted,
/// each with its own Stop that is always there: a phone has no hover) and "Finished · N" ("Ended · N" for processes) under it, dimmed, the last to end first, with Clear. It reads the conversation live: when the last one that ran ends the page stays, the row goes down to
/// Finished and the running line goes; a page with nothing left goes back to the chat. The provider runs and the sessions the chat created are the host's to stop and clear, so they have no Stop or Clear and a tap on one opens that session over the conversation, as a run does.
struct BackgroundPageScreen: View {
    let route: BackgroundRoute
    let servers: PhoneServers
    let list: SessionsList
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSession) private var openSession
    @Environment(\.openSubagent) private var openSubagent
    @Environment(\.pieceTheme) private var theme

    private var model: ConversationModel { route.model }
    private var kind: BackgroundKind { route.kind }
    private var title: String { model.openSubagent?.header.title ?? list.row(for: model.key)?.title ?? model.hostTitle ?? "" }
    private var project: String? { list.row(for: model.key)?.workspace }
    private var offline: Bool { servers.connections.connection(for: model.key.host)?.downSince != nil }

    /// What the host lists as handed over by the open chat; a subagent's view launched none.
    private var handed: HandedOverLists {
        model.openCall == nil ? HandedOverLists(of: model.key.id, in: servers.connections.connection(for: model.key.host)?.sessions?.active ?? [], connections: servers.connections) : .empty
    }

    private var counts: BackgroundCounts {
        switch kind {
        case .subagents: model.subagents.counts
        case .runs: handed.runs.counts
        case .created: handed.sessions.counts
        case .processes: model.processesCard?.counts ?? BackgroundCounts(running: 0, finished: 0)
        }
    }

    var body: some View {
        let page = BackgroundPage(kind: kind, counts: counts)
        ThemedList {
            switch kind {
            case .subagents: subagents(page)
            case .processes: processes(page)
            case .runs: handedOver(handed.runs, page)
            case .created: handedOver(handed.sessions, page)
            }
        }
        .navigationTitle(kind.title())
        .navigationSubtitle(page.subtitle(chat: title))
        .navigationBarTitleDisplayMode(.large)
        .connectionCapsuleAbove(servers, only: model.key.host)
        .onChange(of: counts.isVisible) { _, visible in if visible == false { dismiss() } }
        .accessibilityElement(children: .contain)
    }

    // MARK: sections

    @ViewBuilder private func subagents(_ page: BackgroundPage) -> some View {
        let list = model.subagents
        if page.hasRunning {
            Section {
                ForEach(list.running) { subagent in
                    SubagentPageRow(subagent: subagent, stop: subagent.taskId.map { task in { Task { await model.stopTask(task) } } }, offline: offline) { open(subagent) }
                        .listRowBackground(Color.thought.opacity(0.1))
                }
            } header: {
                sectionLine(Copy.chatSectionRunning(count: list.running.count), running: true, off: offline, action: page.offersStopAll ? (Copy.chatStopAll(), { Task { await model.stopSubagents() } }) : nil)
            }
        }
        if page.hasEnded {
            Section {
                ForEach(list.finished) { subagent in SubagentPageRow(subagent: subagent, stop: nil, offline: offline) { open(subagent) } }
            } header: {
                sectionLine(kind.endedTitle(count: list.finished.count), running: false, action: (Copy.chatClear(), { model.clearFinishedSubagents() }))
            }
        }
    }

    @ViewBuilder private func processes(_ page: BackgroundPage) -> some View {
        if let card = model.processesCard {
            if page.hasRunning {
                Section {
                    ForEach(card.running, id: \.id) { process in
                        ProcessPageRow(process: process, project: project, offline: offline) { Task { await model.stopTask(process.id) } }
                            .listRowBackground(Color.thought.opacity(0.1))
                    }
                } header: {
                    sectionLine(Copy.chatSectionRunning(count: card.running.count), running: true, off: offline, action: page.offersStopAll ? (Copy.chatStopAll(), { Task { await model.stopProcesses() } }) : nil)
                }
            }
            if page.hasEnded {
                Section {
                    ForEach(card.ended) { EndedProcessPageRow(process: $0) }
                } header: {
                    sectionLine(kind.endedTitle(count: card.ended.count), running: false, action: (Copy.chatClear(), { model.clearEndedProcesses() }))
                }
            }
        }
    }

    @ViewBuilder private func handedOver(_ items: HandedOverList, _ page: BackgroundPage) -> some View {
        if page.hasRunning {
            Section {
                ForEach(items.running, id: \.rowId) { handedOverRow($0).listRowBackground(Color.thought.opacity(0.1)) }
            } header: { sectionLine(Copy.chatSectionRunning(count: items.running.count), running: true, action: nil) }
        }
        if page.hasEnded {
            Section {
                ForEach(items.finished, id: \.rowId) { handedOverRow($0) }
            } header: { sectionLine(kind.endedTitle(count: items.finished.count), running: false, action: nil) }
        }
    }

    private func handedOverRow(_ item: HandedOver) -> some View {
        HandedOverPageRow(item: item, host: item.place?.id ?? model.key.host) { openSession(SessionKey(host: item.place?.id ?? model.key.host, id: item.id)) }
    }

    private func open(_ subagent: Subagent) { openSubagent(SubagentRoute(model: model, call: subagent.id, levels: route.levels + 1)) }

    /// The line over a section: "Running · 2" in the accent, "Finished · 3" in grey, and at its end a link (Stop all, Clear).
    private func sectionLine(_ title: String, running: Bool, off: Bool = false, action: (title: String, run: () -> Void)?) -> some View {
        HStack {
            Text(title).foregroundStyle(running ? theme.accent : Color.secondary)
            Spacer(minLength: Tokens.Space.s8)
            if let action { Button(action.title, action: action.run).buttonStyle(.borderless).textCase(nil).disabled(off) }
        }
        .scaledFont(13, weight: .semibold)
        .textCase(nil)
    }
}

// MARK: rows

/// The mark of a row that ended: a check, a red warning triangle or a stop square; while it runs a still violet dot, never a spinner.
private struct LeadMark: View {
    enum Kind { case running, completed, failed, stopped }
    let kind: Kind

    var body: some View {
        Group {
            switch kind {
            case .running: Circle().fill(Color.thought).frame(width: 8, height: 8)
            case .completed: Glyph(.check, size: 14, bold: true).foregroundStyle(.green)
            case .failed: Glyph(.warning, size: 14).foregroundStyle(.red)
            case .stopped: Glyph(.stopFilled, size: 10).foregroundStyle(.secondary)
            }
        }
        .frame(width: 20).accessibilityHidden(true)
    }
}

/// The Stop of a row, always there: a ring with a square in it, 44 pt to touch.
private struct StopButton: View {
    let name: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Glyph(.stopFilled, size: 10).foregroundStyle(.primary)
                .frame(width: 28, height: 28).overlay(Circle().strokeBorder(Color.primary, lineWidth: 1.5))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.borderless).tint(.primary)
        .accessibilityLabel(Copy.chatStopTask(name: name))
    }
}

/// A subagent: its title over its type and what it does (or how it ended), the timer at the right (live while it runs, then how long it took and how long ago), and while it runs its Stop when the host can stop it. A tap opens that subagent.
private struct SubagentPageRow: View {
    let subagent: Subagent
    let stop: (() -> Void)?
    let offline: Bool
    let open: () -> Void

    private var lead: LeadMark.Kind {
        switch subagent.status {
        case .running: .running
        case .completed: .completed
        case .failed: .failed
        case .stopped: .stopped
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            Button(action: open) {
                HStack(spacing: Tokens.Space.s10) {
                    LeadMark(kind: lead)
                    VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                        Text(subagent.name).scaledFont(16, weight: subagent.status == .running ? .bold : .semibold).lineLimit(1)
                        Text(subagent.pageLine()).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: Tokens.Space.s8)
                    timer
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(subagent.spoken())
            .accessibilityHint(Copy.chatSubagentOpensHint())
            if subagent.status == .running, let stop { StopButton(name: subagent.name, action: stop).disabled(offline).opacity(offline ? 0.4 : 1) }
        }
        .opacity(subagent.status == .running ? 1 : 0.62)
    }

    @ViewBuilder private var timer: some View {
        if subagent.status == .running {
            TickingTimeline(every: 1) { context in Text(workingElapsed(max(0, subagent.elapsedMs(now: Int(context.date.timeIntervalSince1970 * 1000)) / 1000))).scaledFont(13).monospacedDigit().foregroundStyle(.secondary) }
        } else {
            TickingTimeline(every: 60) { context in
                Text("\(formatCallDuration(subagent.elapsedMs(now: 0))) · \(agoWords(since: subagent.endedAt ?? subagent.startedAt, now: Int(context.date.timeIntervalSince1970 * 1000)))")
                    .scaledFont(13).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}

/// A process that runs: its command in monospace, cut in the middle because the end of a command is what tells two apart, where it runs and since when under it, how long it has run and its Stop. It opens nothing.
private struct ProcessPageRow: View {
    let process: CarrierCore.BackgroundTask
    let project: String?
    let offline: Bool
    let stop: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Space.s4) {
            HStack(spacing: Tokens.Space.s10) {
                LeadMark(kind: .running)
                VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                    Text(process.name).scaledFont(14, weight: .semibold, design: .monospaced).lineLimit(1).truncationMode(.middle)
                    TickingTimeline(every: 60) { context in
                        if let line = process.startedLine(project: project, now: context.date) { Text(line).scaledFont(13).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
                Spacer(minLength: Tokens.Space.s8)
                if let started = process.startedAt {
                    TickingTimeline(every: 1) { context in Text(workingElapsed(Int(context.date.timeIntervalSince(started)))).scaledFont(13).monospacedDigit().foregroundStyle(.secondary) }
                }
            }
            .accessibilityElement(children: .combine)
            StopButton(name: process.name, action: stop).disabled(offline).opacity(offline ? 0.4 : 1)
        }
    }
}

/// A process that ended: its command, how it ended and how long it took under it, and how long ago at the right.
private struct EndedProcessPageRow: View {
    let process: EndedProcess

    private var lead: LeadMark.Kind {
        switch process.outcome {
        case .completed: .completed
        case .failed: .failed
        case .stopped: .stopped
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Space.s10) {
            LeadMark(kind: lead)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(process.command).scaledFont(14, design: .monospaced).lineLimit(1).truncationMode(.middle)
                Text("\(process.outcome.words()) · \(formatCallDuration(process.durationMs))").scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: Tokens.Space.s8)
            TickingTimeline(every: 60) { context in
                Text(process.ago(now: Int(context.date.timeIntervalSince1970 * 1000))).scaledFont(13).foregroundStyle(.secondary).lineLimit(1)
            }
            .fixedSize()
        }
        .opacity(0.62)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(process.spoken())
    }
}

/// A provider run or a session the chat created: the agent's mark, the task, the agent's name under it and the state as a pill (Needs you filled, Working and Done tinted); a tap opens that session over the conversation.
private struct HandedOverPageRow: View {
    let item: HandedOver
    let host: String
    let open: () -> Void

    private var name: String { item.title.isEmpty ? Copy.chatReferenceUntitled() : item.title }
    private var opens: Bool { HostPlace.opens(item.place) }

    var body: some View {
        Group {
            if opens {
                Button(action: open) { line.contentShape(Rectangle()) }.buttonStyle(.plain)
            } else {
                line
            }
        }
        .opacity(item.state.running ? 1 : 0.62)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.spoken(name: name))
        .accessibilityAddTraits(opens ? .isButton : [])
    }

    private var line: some View {
        HStack(spacing: Tokens.Space.s10) {
            HandedOverMark(item: item, host: host, size: 22).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(name).scaledFont(16, weight: item.state.running ? .bold : .semibold).lineLimit(1)
                HStack(spacing: Tokens.Space.s6) {
                    if let place = item.place { HostTag(place) }
                    if item.agent.isEmpty == false { Text(ProviderIdentityStore.shared.shortName(of: item.agent, host: item.place?.id ?? host)).scaledFont(13).foregroundStyle(.secondary).lineLimit(1) }
                }
            }
            Spacer(minLength: Tokens.Space.s8)
            pill
            if opens { Glyph(.chevronRight, size: 12).foregroundStyle(.tertiary) }
        }
    }

    @ViewBuilder private var pill: some View {
        switch item.state {
        case .needsYou: Badge(item.state.words(), tone: .warning, style: .solid).fixedSize()
        case .working: Badge(item.state.words(), tone: .color(RGBA(hex: Tokens.Status.thought.light)), style: .soft).fixedSize()
        case .done: Badge(item.state.words(), tone: .success).fixedSize()
        case .failed: Badge(item.state.words(), tone: .danger).fixedSize()
        case .interrupted: Badge(item.state.words(), tone: .neutral).fixedSize()
        }
    }
}

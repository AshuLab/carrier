#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The fold card's page: the cases of the feed that draw it, each made of the same card and rows, and the three that move (a run, a preparation, a delegation).
struct ComponentFoldCardVariants: View {
    var body: some View {
        ComponentSection("1 · a tool group — folded and open, with its kinds of step as the accessory") {
            ComponentSample("FoldCard(label:, open:, toggle:, summary:, time:, title:) { rows }.foldAccessory { kinds }") {
                Folding { open, toggle in
                    FoldCard(label: Copy.chatGroupWorked(), open: open, toggle: toggle, summary: Copy.chatSummarySteps(count: 8), time: .fixed(ms: 17_000), title: Copy.chatGroupWorked()) { steps }
                        .foldAccessory { kinds([.thought, .shell, .read]) }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("open: true, and a call that opens to its panels") {
                Folding(open: true) { open, toggle in
                    FoldCard(label: Copy.chatGroupWorked(), open: open, toggle: toggle, summary: Copy.chatSummarySteps(count: 4), time: .fixed(ms: 2_394_000), title: Copy.chatGroupWorked()) { OpeningSteps() }
                        .foldAccessory { kinds([.thought, .shell, .skill]) }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("alert: the group ended and one call failed; the title stays as it is") {
                Folding { open, toggle in
                    FoldCard(label: Copy.chatGroupWorked(), open: open, toggle: toggle, summary: Copy.chatSummarySteps(count: 18), alert: Copy.chatToolFailedCount(count: 1), time: .fixed(ms: 125_000), title: sample(.changed)) { steps }
                        .foldAccessory { kinds([.thought, .read, .edit, .shell]) }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("status: .failed — the whole turn ended in error") {
                Folding { open, toggle in
                    FoldCard(label: sample(.title), open: open, toggle: toggle, status: .failed, summary: Copy.chatSummarySteps(count: 8), time: .fixed(ms: 17_000), title: sample(.failed)) { steps }
                        .foldAccessory { kinds([.thought, .shell]) }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("foldable: false — nothing to open yet; the chevron keeps its place") {
                FoldCard(label: Copy.chatGroupThought(), open: false, foldable: false, toggle: {}, time: .fixed(ms: 2_000), title: Copy.chatGroupThought()) { EmptyView() }
                    .padding(Tokens.Space.s10)
            }
            ComponentSample("a narrow room: the words fade out, the right side keeps its place", width: 300) {
                Folding { open, toggle in
                    FoldCard(label: sample(.longTitle), open: open, toggle: toggle, summary: Copy.chatSummarySteps(count: 8), time: .fixed(ms: 64_000), title: sample(.longTitle)) { steps }
                }
                .padding(Tokens.Space.s10)
            }
        }
        ComponentSection("2 · a run that goes — folded: the glow, the words that roll, the timers and the end all happen on its one line") {
            ComponentSample("live:, titleKey:, time: .running(since:, turnSince:) — press the buttons to take it through a run", width: componentColumn * 2 + Tokens.Space.s20) {
                LiveRun().padding(Tokens.Space.s10)
            }
        }
        ComponentSection("3 · the preparation of a session — foldTrailing (Cancel) and foldFooter (the notice, Try again)") {
            ComponentSample("open and not foldable while it goes; it folds once it is done", width: componentColumn * 2 + Tokens.Space.s20) {
                Preparation().padding(Tokens.Space.s10)
            }
        }
        ComponentSection("4 · a delegation — a row of its own for each agent, with its own state") {
            ComponentSample("one agent: the line itself, opening to the task") {
                Folding { open, toggle in
                    FoldCard(label: Copy.chatDelegationTitle(), open: open, toggle: toggle, status: .done, summary: sample(.detail), time: .fixed(ms: 64_000), title: Copy.chatDelegationTitle()) {
                        Text(sample(.longDetail)).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s28).padding(.bottom, Tokens.Space.s6)
                    }
                    .foldAccessory { Badge(sample(.tag)) }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("several: pick what the agents are doing", width: componentColumn * 2 + Tokens.Space.s20) {
                Delegation().padding(Tokens.Space.s10)
            }
        }
        ComponentSection("5 · a result") {
            ComponentSample("status: .mark(icon, tone) — the card's own mark, and its evidence") {
                Folding { open, toggle in
                    FoldCard(label: sample(.title), open: open, toggle: toggle, status: .mark(.checkCircle, .good), summary: "· \(sample(.value))", title: sample(.title)) {
                        Text(sample(.longDetail)).codeFont(11.5).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s6).padding(.bottom, Tokens.Space.s4)
                    }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("a warning mark") {
                FoldCard(label: sample(.title), open: false, foldable: false, toggle: {}, status: .mark(.warning, .warning), title: sample(.title)) { EmptyView() }
                    .padding(Tokens.Space.s10)
            }
        }
        ComponentSection("6 · the rows (FoldCardRow) — a call, a thought, a step and a task") {
            ComponentSample("call: label, subject, result — and the same failed") {
                VStack(spacing: Tokens.Space.none) {
                    FoldCardRow(.call(label: "Bash", subject: "pnpm test --filter carrier"), node: .icon(StepKind.shell.icon), result: "done")
                    FoldCardRow(.call(label: "Read", subject: "/Users/vemec/…/src/sessions/instructions.ts"), node: .icon(StepKind.read.icon), result: "37 lines")
                    FoldCardRow(.call(label: "Skill", subject: "solve:ship"), node: .icon(StepKind.skill.icon), result: "Launching skill: solve:ship")
                    FoldCardRow(.call(label: "Bash", subject: "python3 - <<'EOF'"), node: .failed, result: "failed", state: .failed)
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("thought (two lines, all of it when opened) and step") {
                VStack(spacing: Tokens.Space.none) {
                    Folding { open, toggle in FoldCardRow(.thought(sample(.longDetail) + " " + sample(.longDetail)), node: .thought, open: open, toggle: toggle) { EmptyView() } }
                    FoldCardRow(.step(sample(.row)), node: .icon(.gitBranch))
                    FoldCardRow(.step(sample(.row)), node: .running, state: .live)
                }
                .padding(Tokens.Space.s10)
            }
        }
    }

    private func kinds(_ kinds: [StepKind]) -> some View {
        let size = AvatarSize(LogMetrics.node)
        let quiet = AvatarFill.soft(.primary, opacity: 0.14)
        return AvatarGroup(kinds, id: \.self, max: 4, size: size, shape: .circle, label: "", fill: quiet) { kind in
            Avatar(size: size, shape: .circle, fill: kind == .thought ? .soft(.thought, opacity: 0.24) : quiet) { _ in
                Glyph(kind.icon, size: LogMetrics.nodeGlyph, bold: true).foregroundStyle(kind == .thought ? Color.thought : Color.primary.opacity(0.85))
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            FoldCardRow(.thought(sample(.longDetail)), node: .thought)
            FoldCardRow(.call(label: "Bash", subject: "pnpm test --filter carrier"), node: .icon(StepKind.shell.icon), result: "done")
            FoldCardRow(.call(label: "Read", subject: "src/login.ts"), node: .icon(StepKind.read.icon), result: "37 lines")
        }
    }
}

/// Holds the card's open state, as the owner of a real one would.
private struct Folding<Card: View>: View {
    @State private var open: Bool
    let card: (Bool, @escaping () -> Void) -> Card

    init(open: Bool = false, @ViewBuilder card: @escaping (Bool, @escaping () -> Void) -> Card) { (_open, self.card) = (State(initialValue: open), card) }

    var body: some View { card(open) { open.toggle() } }
}

/// Rows with one that opens to the panels of its command and its output.
private struct OpeningSteps: View {
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.none) {
            FoldCardRow(.thought(sample(.longDetail)), node: .thought)
            FoldCardRow(.call(label: "Skill", subject: "solve:ship"), node: .icon(StepKind.skill.icon), result: "Launching skill: solve:ship")
            FoldCardRow(.call(label: "Bash", subject: "grep -n -i -A3 \"slice delivery\" docs/agents/solve.md | head -10"), node: .icon(StepKind.shell.icon), result: "done", open: open, toggle: { open.toggle() }) {
                VStack(alignment: .leading, spacing: Tokens.Space.s10) {
                    CodeBlockView(language: "bash", code: "grep -n -i -A3 \"slice delivery\" docs/agents/solve.md | head -10")
                    CodeBlockView(language: Copy.chatCodeOutput(), code: "# Slice delivery - github\n\nSteps 2-6 when **Slice delivery** in `docs/agents/solve.md` is `github`.")
                }
            }
        }
    }
}

private func nowMs() -> Int { Int(Date().timeIntervalSince1970 * 1000) }

/// A tool group that goes: it starts folded and everything it does is on its line.
private struct LiveRun: View {
    enum Phase { case live, waiting, done, failed }
    private struct Step { let chip: KindChip; let words: String?; let call: Bool }
    private static let steps = [
        Step(chip: .thinking, words: nil, call: false),
        Step(chip: .shell, words: "Running pnpm test --filter carrier", call: true),
        Step(chip: .thinking, words: nil, call: false),
        Step(chip: .read, words: "Reading src/login.ts", call: true),
        Step(chip: .thinking, words: nil, call: false),
        Step(chip: .edit, words: "Editing FoldCard.swift", call: true),
        Step(chip: .subagents(1), words: "Waiting for them…", call: true)]

    @State private var phase = Phase.live
    @State private var index = 0
    @State private var count = 14
    @State private var open = false
    @State private var turnSince = nowMs() - 45_000
    @State private var callSince: Int?
    @State private var endedAt: Int?

    private var step: Step { Self.steps[index] }
    private var running: Bool { phase == .live || phase == .waiting }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s6) {
                Button(sample(.next)) { advance() }.disabled(phase != .live)
                Button(sample(.wait)) { phase = .waiting; callSince = nil }.disabled(phase != .live)
                Button(sample(.finish)) { end(.done) }.disabled(running == false)
                Button(sample(.fail)) { end(.failed) }.disabled(running == false)
                Button(sample(.restart)) { restart() }
            }
            .buttonStyle(CarrierButtonStyle(.ghost))
            FoldCard(
                label: running ? (step.words ?? Copy.chatToolThinking()) : Copy.chatGroupWorked(), open: open, toggle: { open.toggle() },
                status: phase == .failed ? .failed : running ? (callSince == nil ? .thinking : .running) : .none,
                summary: running ? Copy.chatToolStep(count: count) : Copy.chatSummarySteps(count: count - 13),
                time: running ? .running(since: callSince, turnSince: turnSince, slowAfterMs: slowCallMs) : .fixed(ms: (endedAt ?? nowMs()) - turnSince),
                live: running ? FoldLive(waiting: phase == .waiting) : nil,
                titleKey: titleKey,
                titleView: { title },
                content: {
                    VStack(alignment: .leading, spacing: Tokens.Space.none) {
                        FoldCardRow(.thought(sample(.longDetail)), node: .thought)
                        FoldCardRow(.call(label: "Bash", subject: "pnpm test --filter carrier"), node: .icon(StepKind.shell.icon), result: "done")
                    }
                })
        }
    }

    private var titleKey: String {
        switch phase {
        case .waiting: "waiting"
        case .done, .failed: phase == .failed ? "failed" : "done"
        case .live: "\(step.chip.label())|\(step.words ?? "")"
        }
    }

    @ViewBuilder private var title: some View {
        switch phase {
        case .waiting:
            HStack(spacing: Tokens.Space.s8) {
                KindChipView(chip: .needsYou)
                Text(Copy.chatToolWaitingForAnswer()).scaledFont(12.5, weight: .semibold).foregroundStyle(.secondary).lineLimit(1)
            }
        case .done, .failed:
            Text(phase == .failed ? sample(.failed) : Copy.chatGroupWorked()).scaledFont(12.5, weight: .semibold).foregroundStyle(phase == .failed ? Color.red : .primary)
        case .live:
            HStack(spacing: Tokens.Space.s8) {
                KindChipView(chip: step.chip)
                if let words = step.words { Text(words).scaledFont(12.5, weight: .semibold).foregroundStyle(.secondary).lineLimit(1).modifier(Shimmer(active: true)) }
            }
        }
    }

    private func advance() {
        index = (index + 1) % Self.steps.count
        count += 1
        callSince = step.call ? nowMs() : nil
    }

    private func end(_ outcome: Phase) { endedAt = nowMs(); callSince = nil; phase = outcome }

    private func restart() { phase = .live; index = 0; count = 14; turnSince = nowMs() - 45_000; callSince = nil; endedAt = nil }
}

/// The preparation of a session, step by step: Cancel at the right while it goes, and under the rows what is wrong and Try again.
private struct Preparation: View {
    enum Phase { case going, failed, done }
    private static let steps = ["Made the worktree", "Started the agent", "The agent answered"]

    @State private var phase = Phase.going
    @State private var shown = 1
    @State private var open = true

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            HStack(spacing: Tokens.Space.s6) {
                Button(sample(.next)) { if shown == Self.steps.count { phase = .done; open = false } else { withAnimation(.smooth(duration: 0.3)) { shown += 1 } } }.disabled(phase != .going)
                Button(sample(.fail)) { phase = .failed }.disabled(phase != .going)
                Button(sample(.restart)) { phase = .going; shown = 1; open = true }
            }
            .buttonStyle(CarrierButtonStyle(.ghost))
            card
        }
    }

    private var card: some View {
        let title = phase == .done ? Copy.epicsPrepDone() : phase == .failed ? Copy.epicsPrepFailed() : Copy.epicsPrepPreparing()
        return FoldCard(
            label: title, open: open, foldable: phase == .done, toggle: { open.toggle() },
            status: phase == .done ? .none : phase == .failed ? .failed : .running,
            time: phase == .done ? .fixed(ms: 4_000) : nil,
            title: title
        ) {
            VStack(alignment: .leading, spacing: Tokens.Space.none) {
                ForEach(Array(Self.steps.prefix(shown).enumerated()), id: \.offset) { index, words in
                    let last = index == shown - 1
                    FoldCardRow(.step(words), node: last && phase == .going ? .running : last && phase == .failed ? .failed : .icon(.gitBranch), state: last && phase == .failed ? .failed : .normal)
                }
            }
        }
        .foldTrailing { if phase == .going { Button(Copy.epicsCancel()) { phase = .failed }.buttonStyle(CarrierButtonStyle(.bare)).foregroundStyle(.secondary) } }
        .foldFooter {
            if phase == .failed {
                VStack(alignment: .leading, spacing: Tokens.Space.s6) {
                    Text(sample(.longError)).scaledFont(11.5).foregroundStyle(.red)
                    Button(Copy.epicsTryAgain()) { phase = .going; shown = 1 }.buttonStyle(.carrier(.glass))
                }
                .padding(.leading, Tokens.Space.s28).padding(.vertical, Tokens.Space.s6)
            }
        }
    }
}

/// A delegation to several agents: the line sums them up, and a row says where each is.
private struct Delegation: View {
    enum Agent: String, CaseIterable { case working, needsYou, done, failed }
    private static let scenarios: [(name: String, states: [Agent])] = [
        ("All working", [.working, .working, .working]), ("One needs you", [.working, .needsYou, .working]),
        ("One done", [.done, .working, .working]), ("One failed", [.done, .failed, .working]), ("All done", [.done, .done, .done])]

    @State private var scenario = 1
    @State private var open = true

    private var states: [Agent] { Self.scenarios[scenario].states }
    private var running: Bool { states.contains(.working) || states.contains(.needsYou) }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s10) {
            Picker("", selection: $scenario) { ForEach(Self.scenarios.indices, id: \.self) { Text(Self.scenarios[$0].name).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 420)
            FoldCard(
                label: Copy.chatDelegationTitle(), open: open, toggle: { open.toggle() },
                status: states.contains(.needsYou) ? .waiting : states.contains(.working) ? .running : states.contains(.failed) ? .failed : .done,
                summary: Copy.chatDelegationAgents(count: states.count), time: .fixed(ms: 130_000), title: Copy.chatDelegationTitle()
            ) {
                VStack(alignment: .leading, spacing: Tokens.Space.none) {
                    SettingsDivider().padding(.horizontal, -Tokens.Space.s10)
                    ForEach(Array(states.enumerated()), id: \.offset) { index, state in row(state, index) }
                }
            }
        }
    }

    @ViewBuilder private func row(_ state: Agent, _ index: Int) -> some View {
        let node: FoldNode = state == .working ? .running : state == .failed ? .failed : .icon(.checkCircle)
        FoldCardRow(.task(sample(.rowDetail)), node: node, result: state == .failed ? "Failed" : "1m 04s", tone: state == .failed ? .bad : .quiet, state: state == .working ? .live : state == .done && running ? .dimmed : state == .failed ? .failed : .normal, height: 30)
            .foldRowAccessory { Badge(["claude-opus", "codex", "gemini"][index]) }
            .foldRowTrailing { if state == .needsYou { Badge(Copy.chatDelegationNeedsYou(), tone: .warning).fixedSize() } }
    }
}
#endif

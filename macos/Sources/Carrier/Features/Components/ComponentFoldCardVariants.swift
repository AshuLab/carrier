#if !CARRIER_RELEASE
import CarrierCore
import CarrierUI
import SwiftUI

/// The fold card's page: each card of the feed that draws it, made of the same card and rows, and the ones that move (a run, a preparation).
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
            ComponentSample("live:, titleKey:, time: .live — press the buttons to take it through a run", width: componentColumn * 2 + Tokens.Space.s20) {
                LiveRun().padding(Tokens.Space.s10)
            }
        }
        ComponentSection("3 · the preparation of a session — foldAction (Cancel) and foldFooter (the notice, Try again)") {
            ComponentSample("open and not foldable while it goes; it folds once it is done", width: componentColumn * 2 + Tokens.Space.s20) {
                Preparation().padding(Tokens.Space.s10)
            }
        }
        ComponentSection("4 · what the agent handed over (DelegationCard) — a kind mark, a badge for another agent, the first line, the arrow that opens it") {
            ComponentSample("status: .mark(icon, .quiet), foldAccessory { Badge }, foldAction { IconButton }") {
                Folding { open, toggle in
                    FoldCard(label: Copy.chatHandOverSession(), open: open, toggle: toggle, status: .mark(.messages, .quiet), summary: sample(.row), title: Copy.chatHandOverSession()) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s4) {
                            Text(Copy.chatDelegationTask()).sectionLabel()
                            Text(sample(.longDetail)).scaledFont(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Text(Copy.chatHandOverWhere()).sectionLabel().padding(.top, Tokens.Space.s4)
                            Text(Copy.chatHandOverWhereSession()).scaledFont(12).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s28)
                    }
                    .foldAccessory { Badge(sample(.tag)).fixedSize() }
                    .foldAction { IconButton(icon: .arrowUpRight, name: sample(.show), size: .mini) {} }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("a refused call: foldFooter says so under the line, folded or not") {
                Folding { open, toggle in
                    FoldCard(label: Copy.chatHandOverRun(), open: open, toggle: toggle, status: .mark(.cpu, .quiet), summary: sample(.row), title: Copy.chatHandOverRun()) {
                        Text(Copy.chatHandOverRunsOn()).sectionLabel().frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s28)
                    }
                    .foldFooter { Text(sample(.saveFailed)).scaledFont(12).foregroundStyle(.red).padding(.leading, Tokens.Space.s28) }
                }
                .padding(Tokens.Space.s10)
            }
        }
        ComponentSection("5 · what came back (HandBackRow) — open until it is folded; the state's mark is the lead") {
            ComponentSample("status: .done") { handBack(.done, Copy.chatHandBackAnswered()) }
            ComponentSample("status: .failed") { handBack(.failed, sample(.failed)) }
            ComponentSample("status: .waiting") { handBack(.waiting, Copy.chatDelegationNeedsYou()) }
        }
        ComponentSection("6 · a session's result — a mark of the card's own, the verdict as the summary or, when it is bad, as the alert") {
            ComponentSample("status: .mark(.checkCircle, .good), summary: \"· verdict\"") {
                Folding { open, toggle in
                    FoldCard(label: sample(.title), open: open, toggle: toggle, status: .mark(.checkCircle, .good), summary: "· \(sample(.value))", title: sample(.title)) {
                        Text(sample(.longDetail)).codeFont(11.5).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s6).padding(.bottom, Tokens.Space.s4)
                    }
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("status: .mark(.warning, .warning), alert, foldFooter for the reason") {
                Folding { open, toggle in
                    FoldCard(label: sample(.title), open: open, toggle: toggle, status: .mark(.warning, .warning), alert: sample(.value), title: sample(.title)) {
                        Text(sample(.longDetail)).codeFont(11.5).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s6)
                    }
                    .foldFooter {
                        Text(sample(.longError)).scaledFont(12).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Tokens.Space.s10).padding(.vertical, Tokens.Space.s8)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.control).fill(Color.orange.opacity(0.14)))
                    }
                }
                .padding(Tokens.Space.s10)
            }
        }
        ComponentSection("7 · the rows (FoldCardRow) — a call, a thought and a step") {
            ComponentSample("call: label, subject, result — and the same failed") {
                VStack(spacing: Tokens.Space.none) {
                    FoldCardRow(.call(label: "Bash", subject: "pnpm test --filter carrier"), node: .icon(StepKind.shell.icon), result: "done")
                    FoldCardRow(.call(label: "Read", subject: "/Users/vemec/…/src/sessions/instructions.ts"), node: .icon(StepKind.read.icon), result: "37 lines")
                    FoldCardRow(.call(label: "Skill", subject: "solve:ship"), node: .icon(StepKind.skill.icon), result: "Launching skill: solve:ship")
                    FoldCardRow(.call(label: "Bash", subject: "python3 - <<'EOF'"), node: .icon(StepKind.shell.icon), result: "failed", failed: true)
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("call on a session: foldRowSubject { link }, and one that goes") {
                VStack(spacing: Tokens.Space.none) {
                    FoldCardRow(.call(label: "Read", subject: ""), node: .icon(StepKind.read.icon), result: "3 messages")
                        .foldRowSubject { Button {} label: { Text(sample(.row)).fontWeight(.semibold).lineLimit(1) }.buttonStyle(.carrier(.link)).frame(maxWidth: .infinity, alignment: .leading) }
                    FoldCardRow(.call(label: "Bash", subject: "pnpm build"), node: .running)
                }
                .padding(Tokens.Space.s10)
            }
            ComponentSample("thought (two lines, all when opened) and step") {
                VStack(spacing: Tokens.Space.none) {
                    Folding { open, toggle in FoldCardRow(.thought(sample(.longDetail) + " " + sample(.longDetail)), node: .thought, open: open, toggle: toggle) { EmptyView() } }
                    FoldCardRow(.step(sample(.row)), node: .icon(.gitBranch))
                    FoldCardRow(.step(sample(.row)), node: .running)
                    FoldCardRow(.step(sample(.row)), node: .failed, failed: true)
                }
                .padding(Tokens.Space.s10)
            }
        }
    }

    private func handBack(_ status: FoldStatus, _ words: String) -> some View {
        Folding(open: true) { open, toggle in
            FoldCard(label: words, open: open, toggle: toggle, status: status, summary: sample(.row), title: words) {
                Text(sample(.longDetail)).scaledFont(12).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, Tokens.Space.s28)
            }
            .foldAction { IconButton(icon: .arrowUpRight, name: sample(.show), size: .mini) {} }
        }
        .padding(Tokens.Space.s10)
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
                time: running ? .live { now in timer(now) } : .fixed(ms: (endedAt ?? nowMs()) - turnSince),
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

    /// What the line reads: the call's own time beside the turn's while that is longer, amber when the call is slow.
    private func timer(_ now: Int) -> LiveTimer {
        let turn = max(0, now - turnSince)
        guard let callSince else { return LiveTimer(primaryMs: turn, turnMs: nil, slow: false) }
        let own = max(0, now - callSince)
        return LiveTimer(primaryMs: own, turnMs: turn > own ? turn : nil, slow: own > slowCallMs)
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
                    FoldCardRow(.step(words), node: last && phase == .going ? .running : last && phase == .failed ? .failed : .icon(.gitBranch), failed: last && phase == .failed)
                }
            }
        }
        .foldAction { if phase == .going { Button(Copy.epicsCancel()) { phase = .failed }.buttonStyle(CarrierButtonStyle(.bare)).foregroundStyle(.secondary) } }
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
#endif

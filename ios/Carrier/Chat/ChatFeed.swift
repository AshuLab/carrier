import CarrierCore
import CarrierUI
import SwiftUI

/// The conversation of an open session: the feed's rows in `FeedController`, the pill that says how many answers came while the person was reading up, and the line that says the session is being read. It reads the model's rows and nothing the person types,
/// so a key never draws it again; the message being written is read by its own row (`StreamingAnswer`).
struct ChatFeed: View {
    let model: ConversationModel
    let host: String
    let script: FixtureScript?
    let retry: () -> Void
    let cancel: () -> Void
    @State private var commands = FeedCommands()
    @State private var atEnd = true
    /// The last row the person saw at the end: the pill counts what came after it.
    @State private var seen: String?
    @State private var opened = FeedOpened()
    /// What covers the feed: the bar, the foot and the keyboard (see `body`); the screen that covers the chat while it is pushed takes them away for a moment, and that is not taken as the foot gone.
    @State private var covered = EdgeInsets()
    /// What the screen says now and whether the feed is the one on screen: another screen pushed over the chat has its own keyboard and bars, which the feed does not take until it comes back.
    @State private var measured = EdgeInsets()
    @State private var shown = true
    @Environment(\.openSession) private var openSession
    @Environment(\.openStep) private var openStep

    var body: some View {
        let items = feedItems(
            rows: model.rows, groups: model.groups, times: model.times, agent: model.agent, busy: model.busy, preparing: model.preparing,
            waiting: pendingApprovals(model.rows).isEmpty == false, takesMessages: model.takesMessages, refused: model.refusedText != nil)
        ZStack {
            if model.loaded {
                // the reader runs under the bar and the foot: what covers it comes in as insets. The geometry of the view that stays in the safe area has the bar's and the foot's (and the keyboard's), and the one that ignores it only the keyboard's, which already shrinks the feed
                GeometryReader { inner in
                    FeedRepresentable(items: items, model: model, host: host, script: script, commands: commands, opened: opened, openSession: openSession, openStep: openStep, atEnd: $atEnd, seen: $seen, retry: retry, cancel: cancel, insets: EdgeInsets(top: covered.top, leading: 0, bottom: max(0, covered.bottom - inner.safeAreaInsets.bottom), trailing: 0))
                }
                .ignoresSafeArea(.container, edges: .vertical)
                    .onChange(of: lastSeenRow(in: items), initial: true) { _, last in if atEnd { seen = last } }
                    .accessibilityElement(children: .contain)
            } else if let failure = model.failure {
                // nothing kept of the session and the server does not answer: what happened, until a read works and the feed takes its place (a deleted session says so in the footer)
                if model.gone == false {
                    AlertView(.warning, title: Copy.chatProblemReadFailed(), line: failure).padding(.horizontal, Tokens.Space.s12).padding(.top, Tokens.Space.s16).frame(maxHeight: .infinity, alignment: .top)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, Tokens.Space.s40).accessibilityLabel(Copy.phoneChatReading())
            }
        }
        .background {
            GeometryReader { outer in
                Color.clear.onChange(of: outer.safeAreaInsets, initial: true) { _, now in
                    guard now.top > 0, now.bottom > 0 else { return }
                    measured = now
                    if shown { covered = now }
                }
            }
        }
        .onAppear { shown = true; covered = measured }
        .onDisappear { shown = false }
        .overlay(alignment: .bottom) {
            let fresh = atEnd ? 0 : newRowCount(in: items, after: seen)
            if fresh > 0 {
                Button { commands.scrollToEnd() } label: {
                    Text(Copy.phoneChatNew(count: fresh)).scaledFont(14, weight: .semibold).padding(.horizontal, Tokens.Space.s16).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .glassSurface(.regular.interactive(), flat: Color(.secondarySystemBackground), in: Capsule())
                .padding(.bottom, Tokens.Space.s8)
                .moving(.scale(scale: 0.8).combined(with: .opacity))
                .accessibilityHint(Copy.phoneChatNewHint())
            }
        }
        .smoothly(0.2, value: atEnd)
    }
}

/// How the screen reaches the feed's list: the pill asks it for the end.
@MainActor final class FeedCommands {
    fileprivate weak var controller: FeedController?

    func scrollToEnd() { controller?.scrollToEnd(animated: true) }
}

private struct FeedRepresentable: UIViewControllerRepresentable {
    let items: [FeedItem]
    let model: ConversationModel
    let host: String
    let script: FixtureScript?
    let commands: FeedCommands
    let opened: FeedOpened
    let openSession: (SessionKey) -> Void
    let openStep: (StepRoute) -> Void
    @Binding var atEnd: Bool
    @Binding var seen: String?
    let retry: () -> Void
    let cancel: () -> Void
    let insets: EdgeInsets

    func makeUIViewController(context: Context) -> FeedController {
        let controller = FeedController()
        commands.controller = controller
        let model = model, host = host, opened = opened, openSession = openSession, openStep = openStep
        let actions = FeedRowActions(
            retry: { Task { await model.retry() } }, continueTurn: { Task { await model.continueTurn() } }, retryPreparation: { Task { await model.retryPreparation() } },
            cancelPreparation: cancel, preparationFailed: { group in group.live && preparationFailed(group.steps, preparation: model.preparation) }, preparationRefusal: { model.preparationRefusal })
        controller.content = { item in
            AnyView(
                FeedItemView(item: item, model: model, host: host, actions: actions)
                    // its own height whatever the cell is given: a card's flexible lines take the room they are offered, which is the height measured before they had grown
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.feedOpened, opened).environment(\.solidSurfaces, true)
                    // what the shared pieces of the agent's work read: what a tap on a session does (the same navigation as the list's rows), where it lives, and who looks (the glow, the shimmer and the rings stop when nobody does)
                    .environment(\.feedActions, FeedActions(model: model, opens: { openSession(SessionKey(host: host, id: $0)) }, seesAll: { row, call in openStep(StepRoute(model: model, row: row, call: call)) }))
                    .environment(\.workingHost, host).environment(Viewing.shared)
                    .themed())
        }
        controller.report.hasOlder = { model.hasOlder }
        controller.report.nearTop = { if model.hasOlder { Task { _ = await model.loadOlder() } } }
        controller.report.atEnd = { end in
            atEndBinding(end)
        }
        return controller
    }

    private func atEndBinding(_ end: Bool) {
        atEnd = end
        model.atEnd = end
        // the line of the agent at work goes when the answer comes: it is not a row to count from
        if end { seen = lastSeenRow(in: items) }
    }

    func updateUIViewController(_ controller: FeedController, context: Context) {
        // never none at the foot (the foot or the home bar is always there): a zero is the geometry of a moment while another screen covers this one
        if insets.bottom > 0 { controller.insets = UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom, right: 0) }
        controller.report.atEnd = { end in atEndBinding(end) }
        if let mode = script?.feedOpen, context.coordinator.openedByScript == false, items.contains(where: { $0.comesAndGoes == false }) {
            context.coordinator.openedByScript = true
            if let after = script?.feedOpenAfter {
                let items = items, opened = opened, back = script?.feedBack == true
                Task {
                    try? await Task.sleep(for: .milliseconds(after))
                    FixtureOpening.tap(mode, items: items, opened: opened, controller: controller)
                    guard back else { return }
                    try? await Task.sleep(for: .seconds(2))
                    FixtureOpening.tap(mode, items: items, opened: opened, controller: controller, folding: true)
                }
            } else {
                // before the first rows are drawn
                FixtureOpening.apply(mode, to: items, in: opened)
            }
        }
        controller.update(items: items)
        if let up = script?.feedUp, context.coordinator.scrolledUp == false, items.isEmpty == false {
            context.coordinator.scrolledUp = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                controller.scrollUp(by: up)
            }
        }
        if let speed = script?.feedScroll, context.coordinator.played == false, items.count > 20 || script?.feedOpen != nil {
            context.coordinator.played = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                controller.playScroll(speed: speed) {}
            }
        }
    }

    func makeCoordinator() -> Played { Played() }

    final class Played {
        var played = false
        var scrolledUp = false
        var openedByScript = false
    }
}

/// Fixture mode's `--fixture-feed-open`: what a person would open by tapping, opened before the feed first draws.
enum FixtureOpening {
    /// What a tap on a run does, played: the row is the touched one, the change is the card's own animation, and the row's place on screen is logged frame by frame.
    @MainActor static func tap(_ mode: String, items: [FeedItem], opened: FeedOpened, controller: FeedController, folding: Bool = false) {
        let ids = apply(mode, to: items, in: opened, dryRun: true)
        guard let first = ids.first else { return }
        controller.touched(row: first)
        let recorder = ToggleRecorder(controller: controller, row: first, next: items.firstIndex { $0.id == first }.flatMap { items.indices.contains($0 + 1) ? items[$0 + 1].id : nil })
        recorder.start()
        withAnimation(.smooth(duration: 0.35)) {
            if folding { for id in ids { opened.replace(row: id, with: []) } } else { apply(mode, to: items, in: opened) }
        }
    }

    /// The runs it opens, by id; `dryRun` opens nothing.
    @discardableResult static func apply(_ mode: String, to items: [FeedItem], in opened: FeedOpened, dryRun: Bool = false) -> [String] {
        var ids: [String] = []
        var runs: [(id: String, group: ToolGroup)] = []
        for item in items { if case .row(.tools(let id, let group)) = item.content, item.comesAndGoes == false { runs.append((id, group)) } }
        let only = Int(mode).flatMap { runs.indices.contains($0 - 1) ? $0 - 1 : nil }
        for (at, run) in runs.enumerated() where only == nil || only == at {
            ids.append(run.id)
            if dryRun { continue }
            opened.set(run.id, open: true)
            guard mode != "runs" else { continue }
            func steps(_ group: ToolGroup, under key: String) {
                for step in group.steps {
                    // a failed call is open by default, and a key would close it
                    if case .call(let call) = step, call.status == .failed { continue }
                    opened.set("\(key)/\(step.id)", open: true)
                }
            }
            steps(run.group, under: run.id)
            for subagent in run.group.subagents {
                opened.set("\(run.id)/\(subagent.id)", open: true)
                steps(subagent.inside, under: "\(run.id)/\(subagent.id)")
            }
        }
        return ids
    }
}

/// Fixture mode's meter of an opening: where a row and the one under it are from the top of the screen at each frame for a second and a half, and whether they ever moved. A tap on a card must leave its line where it was.
@MainActor private final class ToggleRecorder: NSObject {
    let controller: FeedController
    let row: String
    let next: String?
    var link: CADisplayLink?
    var tops: [CGFloat] = []
    var nexts: [CGFloat] = []
    let began = CACurrentMediaTime()

    init(controller: FeedController, row: String, next: String?) {
        (self.controller, self.row, self.next) = (controller, row, next)
    }

    func start() {
        link = CADisplayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
        frame()
    }

    @objc func frame() {
        if let top = controller.distance(of: row) { tops.append(top) }
        if let next, let top = controller.distance(of: next) { nexts.append(top) }
        guard CACurrentMediaTime() - began > 1.5 else { return }
        link?.invalidate()
        let moved = (tops.max() ?? 0) - (tops.min() ?? 0)
        // the steps of the row under it: no frame should move it by more than the growth of one frame
        let jump = zip(nexts, nexts.dropFirst()).map { abs($1 - $0) }.max() ?? 0
        NSLog("FEED toggle steps %@", nexts.map { String(format: "%.0f", $0) }.joined(separator: " "))
        NSLog("FEED toggle row=%@ frames=%d rowTop=%.1f..%.1f moved=%.1f nextTop=%.1f..%.1f biggestStep=%.1f following=%d", row, tops.count, tops.min() ?? 0, tops.max() ?? 0, moved, nexts.min() ?? 0, nexts.max() ?? 0, jump, controller.following ? 1 : 0)
    }
}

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

    var body: some View {
        let items = feedItems(
            rows: model.rows, groups: model.groups, times: model.times, agent: model.agent, busy: model.busy, preparing: model.preparing,
            waiting: pendingApprovals(model.rows).isEmpty == false, takesMessages: model.takesMessages, refused: model.refusedText != nil)
        ZStack {
            if model.loaded {
                FeedRepresentable(items: items, model: model, host: host, script: script, commands: commands, opened: opened, atEnd: $atEnd, seen: $seen, retry: retry, cancel: cancel)
                    .onChange(of: items.last(where: { $0.content != .working })?.id, initial: true) { _, last in if atEnd { seen = last } }
                    .accessibilityElement(children: .contain)
            } else if model.failure == nil {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, Tokens.Space.s40).accessibilityLabel(Copy.phoneChatReading())
            }
        }
        .overlay(alignment: .bottom) {
            let fresh = atEnd ? 0 : newRowCount(in: items, after: seen)
            if fresh > 0 {
                Button { commands.scrollToEnd() } label: {
                    Text(Copy.phoneChatNew(count: fresh)).scaledFont(14, weight: .semibold).padding(.horizontal, Tokens.Space.s16).frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .glassSurface(.regular.interactive(), flat: Color(.secondarySystemBackground), in: Capsule())
                .padding(.bottom, Tokens.Space.s8)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
                .accessibilityHint(Copy.phoneChatNewHint())
            }
        }
        .animation(.smooth(duration: 0.2), value: atEnd)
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
    @Binding var atEnd: Bool
    @Binding var seen: String?
    let retry: () -> Void
    let cancel: () -> Void

    func makeUIViewController(context: Context) -> FeedController {
        let controller = FeedController()
        commands.controller = controller
        let model = model, host = host, opened = opened
        let actions = FeedRowActions(
            retry: { Task { await model.retry() } }, continueTurn: { Task { await model.continueTurn() } }, retryPreparation: { Task { await model.retryPreparation() } },
            cancelPreparation: cancel, preparationFailed: { group in group.live && preparationFailed(group.steps, preparation: model.preparation) }, preparationRefusal: { model.preparationRefusal })
        controller.content = { item in
            AnyView(FeedItemView(item: item, model: model, host: host, actions: actions).environment(\.feedOpened, opened).environment(\.solidSurfaces, true).themed())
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
        if end { seen = items.last(where: { $0.content != .working })?.id }
    }

    func updateUIViewController(_ controller: FeedController, context: Context) {
        controller.report.atEnd = { end in atEndBinding(end) }
        controller.update(items: items)
        if let up = script?.feedUp, context.coordinator.scrolledUp == false, items.isEmpty == false {
            context.coordinator.scrolledUp = true
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                controller.scrollUp(by: up)
            }
        }
        if let speed = script?.feedScroll, context.coordinator.played == false, items.count > 20 {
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
    }
}

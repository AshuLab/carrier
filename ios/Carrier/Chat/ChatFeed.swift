import CarrierCore
import CarrierUI
import SwiftUI

/// The conversation of an open session: the feed's rows in `FeedController`, the way back to the end while the person is reading up, and the line that says the session is being read. It reads the model's rows and nothing the person types,
/// so a key never draws it again; the message being written is read by its own row (`StreamingAnswer`).
struct ChatFeed: View {
    let model: ConversationModel
    let opened: FeedOpened
    let place: FeedPlace
    let dock: ChatDock
    let connection: HostConnection?
    let host: String
    let script: FixtureScript?
    let retry: () -> Void
    let cancel: () -> Void
    @State private var commands = FeedCommands()
    @State private var atEnd = true
    /// The person left the end: the button back to it shows.
    @State private var away = false
    @State private var dockRoom: CGFloat?
    /// The last row the person saw at the end: the button counts what came after it.
    @State private var seen: String?
    /// What covers the feed: the bar, the foot and the keyboard (see `body`); the screen that covers the chat while it is pushed takes them away for a moment, and that is not taken as the foot gone.
    @State private var covered = EdgeInsets()
    /// What the screen says now and whether the feed is the one on screen: another screen pushed over the chat has its own keyboard and bars, which the feed does not take until it comes back.
    @State private var measured = EdgeInsets()
    @State private var shown = true
    /// The card opened in a sheet.
    @State private var card: WorkCardRoute?
    @Environment(\.wideLayout) private var wide
    @Environment(\.openSession) private var openSession
    @Environment(\.openStep) private var openStep
    @Environment(\.openURL) private var openURL
    @AppStorage(Preference.chatShowReasoning) private var showsReasoning
    @AppStorage(Preference.chatLineSpacing) private var lineSpacing
    @AppStorage(Preference.chatMessageSpacing) private var messageSpacing

    var body: some View {
        let items = feedItems(
            rows: model.rows, groups: model.groups, times: model.times, turnStart: model.turnStart, agent: model.agent, busy: model.busy, preparing: model.preparing,
            waiting: pendingApprovals(model.rows).isEmpty == false, takesMessages: model.takesMessages, refused: model.refusedText != nil,
            showsReasoning: showsReasoning)
        // what the rows' heights depend on: a change of it measures them again
        let measure = FeedMeasure(lineSpacing: lineSpacing, messageSpacing: messageSpacing, mono: MonospaceStyle.shared.settings)
        ZStack {
            // a session made from this screen shows its first message at once, while the server is asked
            if model.loaded || model.firstMessage != nil {
                // the reader runs under the bar and the foot: what covers it comes in as insets. The geometry of the view that stays in the safe area has the bar's and the foot's (and the keyboard's), and the one that ignores it only the keyboard's, which already shrinks the feed
                GeometryReader { inner in
                    FeedRepresentable(items: items, measure: measure, showsReasoning: showsReasoning, model: model, host: host, script: script, commands: commands, opened: opened, place: place, wide: wide, openSession: openSession, openStep: openStep, openCard: { card = WorkCardRoute(id: $0) }, atEnd: $atEnd, seen: $seen, room: dockRoom, retry: retry, cancel: cancel, insets: EdgeInsets(top: covered.top, leading: 0, bottom: max(0, covered.bottom - inner.safeAreaInsets.bottom), trailing: 0))
                }
                .ignoresSafeArea(.container, edges: .vertical)
                    .onChange(of: lastSeenRow(in: items), initial: true) { _, last in if atEnd { seen = last } }
                    .accessibilityElement(children: .contain)
            } else if model.unreachable, let connection {
                // nothing kept of the session and the server does not answer, until a read works and the feed takes its place
                // what only the person can fix is the capsule's to say
                if ServerStanding(of: connection).needsPerson == false {
                    // it scrolls: on its side or with large text it does not fit
                    ScrollView {
                        EmptyStateView(
                            icon: .cloudOff, title: Copy.phoneNoticeColdTitle(), line: Copy.phoneNoticeColdLine(name: connection.name),
                            action: (Copy.phoneTryAgain(), { Task { await connection.check() } }), other: (Copy.phoneOpenTailscale(), { Tailscale.open(orElse: openURL) }),
                            actionIcon: .refresh, actionStyle: .glass)
                            .frame(maxWidth: .infinity)
                    }
                    .scrollBounceBehavior(.basedOnSize).defaultScrollAnchor(.center, for: .alignment)
                }
            } else if let failure = model.failure {
                // nothing kept of the session and the read was refused (a deleted session says so in the footer)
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
            VStack(spacing: Tokens.Space.none) {
                let fresh = atEnd ? 0 : newRowCount(in: items, after: seen)
                if away {
                    Button { commands.scrollToEnd() } label: {
                        HStack(spacing: Tokens.Space.s6) {
                            Glyph(.arrowDown, size: 18)
                            if fresh > 0 { Text(Copy.phoneChatNew(count: fresh)).scaledFont(14, weight: .semibold) }
                        }
                        .padding(.horizontal, Tokens.Space.s12).frame(minWidth: 44, minHeight: 44).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .glassSurface(.regular.interactive(), flat: Color.themeRaised, in: Capsule())
                    .padding(.bottom, Tokens.Space.s8)
                    .moving(.scale(scale: 0.8).combined(with: .opacity))
                    .accessibilityLabel(fresh > 0 ? Copy.phoneChatNew(count: fresh) : Copy.phoneChatNewHint())
                    .accessibilityHint(fresh > 0 ? Copy.phoneChatNewHint() : "")
                }
                if model.loaded || model.firstMessage != nil {
                    dock.chatColumn().onGeometryChange(for: CGFloat.self) { $0.size.height } action: { dockRoom = $0 }
                }
            }
        }
        .smoothly(0.2, value: away)
        // a feed that is passing by its end, or growing faster than it follows, is not one the person left
        .task(id: atEnd) {
            if atEnd {
                away = false
            } else {
                try? await Task.sleep(for: .milliseconds(150))
                if Task.isCancelled == false { away = true }
            }
        }
        .sheet(item: $card) { card in
            WorkSheet(model: model, row: card.id, host: host, opens: { openSession(SessionKey(host: $1 ?? host, id: $0)) }).themed()
        }
    }
}

/// How the screen reaches the feed's list: the button asks it for the end.
@MainActor final class FeedCommands {
    fileprivate weak var controller: FeedController?

    func scrollToEnd() { controller?.scrollToEnd(animated: true) }
}

private struct FeedRepresentable: UIViewControllerRepresentable {
    let items: [FeedItem]
    let measure: FeedMeasure
    let showsReasoning: Bool
    let model: ConversationModel
    let host: String
    let script: FixtureScript?
    let commands: FeedCommands
    let opened: FeedOpened
    let place: FeedPlace
    let wide: Bool
    let openSession: (SessionKey) -> Void
    let openStep: (StepRoute) -> Void
    let openCard: (String) -> Void
    @Binding var atEnd: Bool
    @Binding var seen: String?
    let room: CGFloat?
    let retry: () -> Void
    let cancel: () -> Void
    let insets: EdgeInsets

    func makeUIViewController(context: Context) -> FeedController {
        let controller = FeedController()
        commands.controller = controller
        controller.takes(place, wide: wide)
        let model = model, host = host, opened = opened, openSession = openSession, openStep = openStep, openCard = openCard, drawsDiagram = context.environment.drawsDiagram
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
                    .environment(\.feedActions, FeedActions(model: model, opens: { openSession(SessionKey(host: $1 ?? host, id: $0)) }, seesAll: { row, call in openStep(StepRoute(model: model, row: row, call: call)) }))
                    .environment(\.opensCard, openCard).environment(\.drawsDiagram, drawsDiagram)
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
        // the line of the agent at work goes when the answer comes: it is not a row to count from
        if end { seen = lastSeenRow(in: items) }
    }

    func updateUIViewController(_ controller: FeedController, context: Context) {
        // never none at the foot (the foot or the home bar is always there): a zero is the geometry of a moment while another screen covers this one
        if insets.bottom > 0 { controller.insets = UIEdgeInsets(top: insets.top, left: 0, bottom: insets.bottom, right: 0) }
        controller.report.atEnd = { end in atEndBinding(end) }
        controller.room = room
        controller.measure = measure
        controller.update(
            items: items, approval: pendingApprovals(model.rows).first?.approvalId,
            tail: FeedTail(items: items, rows: model.rows, showsReasoning: showsReasoning))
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

import CarrierCore
import CarrierUI
import SwiftUI
import UIKit

/// The side menu of the iPhone: `menu` lies under `page`, and the page slides to the right as a card, with its tab bar, to show it.
/// It follows the finger, and where it settles is `sideMenuEndsOpen`. The page is only moved: scaling it would blur the bar's glass.
struct SideMenu<Menu: View, Page: View>: View {
    @Binding var open: Bool
    /// The page on screen is the root of its tab: a pushed one keeps its left edge to go back.
    let canOpen: Bool
    @ViewBuilder let menu: Menu
    @ViewBuilder let page: Page
    @State private var progress: CGFloat = 0
    @State private var from: CGFloat?
    /// The menu is there only while some of it shows: closed, nothing draws it or reads it.
    @State private var laid = false
    /// The drag is past the point where letting go opens the menu.
    @State private var past = false
    @State private var shown = Shown()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { screen in
            let inset = screen.safeAreaInsets.leading
            let width = min(314, (screen.size.width * 0.82).rounded()) + inset
            ZStack(alignment: .leading) {
                Color.clear.themedWindowBackground().ignoresSafeArea()
                if laid {
                    menu
                        .frame(width: width - inset)
                        .modifier(MenuUnder(progress: progress))
                        .accessibilityAction(.escape) { open = false }
                        .accessibilityHidden(open == false)
                        .allowsHitTesting(open)
                }
                page
                    .accessibilityHidden(open)
                    .overlay {
                        if open {
                            Button { open = false } label: { Color.clear.contentShape(.rect) }
                                .buttonStyle(.plain).ignoresSafeArea().accessibilityLabel(Copy.phoneMenuClose())
                                .accessibilityAction(.escape) { open = false }
                        }
                    }
                    .modifier(PageOver(progress: progress, width: width, shown: shown))
            }
            .gesture(MenuPan(open: open, canOpen: canOpen, edge: sideMenuEdge + inset, moved: { move($0 / width) }, ended: { end($0 / width) }))
        }
        .ignoresSafeArea(.keyboard)
        .onChange(of: open, initial: true) { if from == nil { settle(0) } }
        .onChange(of: open) { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        .sensoryFeedback(.impact(weight: .light), trigger: past) { _, _ in from != nil }
    }

    private func move(_ distance: CGFloat) {
        if from == nil {
            laid = true
            // from where it is seen, which is not `progress` while it still settles
            from = shown.progress
            past = open
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        progress = min(1, max(0, (from ?? 0) + distance))
        past = progress > 0.5
    }

    private func end(_ velocity: CGFloat) {
        guard from != nil else { return }
        open = sideMenuEndsOpen(progress: progress, velocity: velocity)
        from = nil
        settle(velocity)
    }

    private func settle(_ velocity: CGFloat) {
        let target: CGFloat = open ? 1 : 0
        if open { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
        let left = target - progress
        guard left != 0 else {
            laid = open
            return
        }
        laid = true
        withAnimation(reduceMotion ? nil : .interpolatingSpring(duration: 0.38, bounce: 0, initialVelocity: velocity / left)) { progress = target } completion: {
            if open == false, from == nil { laid = false }
        }
    }
}

/// What is on screen of the menu, frame by frame: a drag that takes it halfway starts from there.
private final class Shown { var progress: CGFloat = 0 }

private struct PageOver: ViewModifier, @MainActor Animatable {
    var progress: CGFloat
    let width: CGFloat
    let shown: Shown
    @Environment(\.colorScheme) private var scheme
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        shown.progress = progress
        // the corners come at once and only grow round: by a quarter of the way they are the screen's
        let card = RoundedRectangle(cornerRadius: min(progress * 4, 1) * 55, style: .continuous)
        return content
            .overlay { Color.black.opacity((scheme == .dark ? 0.45 : 0.18) * progress).ignoresSafeArea().allowsHitTesting(false) }
            .clipShape(card)
            .ignoresSafeArea()
            .offset(x: progress * width)
    }
}

private struct MenuUnder: ViewModifier, @MainActor Animatable {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(progress == 0 ? 0 : 0.15 + 0.85 * progress).scaleEffect(0.95 + 0.05 * progress, anchor: .leading)
    }
}

/// UIKit's pan, which can say no before it begins, so the rows' swipes, the scrolls and the back swipe keep theirs.
private struct MenuPan: UIGestureRecognizerRepresentable {
    let open: Bool
    let canOpen: Bool
    let edge: CGFloat
    let moved: (CGFloat) -> Void
    let ended: (CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var open = false
        var canOpen = false
        var edge: CGFloat = 0

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            open || (canOpen && touch.location(in: nil).x <= edge)
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return false }
            let speed = pan.velocity(in: nil)
            // the touch was taken at the edge already
            return sideMenuTakesDrag(open: open, canOpen: canOpen, x: 0, velocity: CGVector(dx: speed.x, dy: speed.y))
        }

        /// Only the other drags wait for this one: a long press that waited would never come, since this one fails when the finger leaves.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        update(context.coordinator)
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { update(context.coordinator) }

    private func update(_ coordinator: Coordinator) { (coordinator.open, coordinator.canOpen, coordinator.edge) = (open, canOpen, edge) }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: moved(pan.translation(in: nil).x)
        case .ended: ended(pan.velocity(in: nil).x)
        case .cancelled, .failed: ended(0)
        default: break
        }
    }
}

/// The way to the menu from the title of a tab's root page (`screenTitle`): none on a wide screen, where the sidebar is.
struct SideMenuOpener {
    /// A host needs the person: the button carries a yellow dot.
    let attention: Bool
    let open: () -> Void
}

extension EnvironmentValues {
    @Entry var sideMenu: SideMenuOpener?
}

/// The menu's button, at the left of a root page's title.
struct SideMenuItem: ToolbarContent {
    let menu: SideMenuOpener?

    var body: some ToolbarContent {
        if let menu {
            ToolbarItem(placement: .topBarLeading) {
                Button(action: menu.open) {
                    Image(systemName: "line.3.horizontal")
                        .overlay(alignment: .topTrailing) {
                            if menu.attention { Circle().fill(Color(Tokens.Status.attention)).frame(width: 9, height: 9).offset(x: 7, y: -7) }
                        }
                }
                .accessibilityLabel(Copy.phoneMenuOpen())
                .accessibilityValue(menu.attention ? Copy.phoneHostsNeedAttention() : "")
            }
        }
    }
}

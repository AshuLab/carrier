import SwiftUI
import UIKit

/// SwiftUI's `TabView` has no tab that only acts: tapping the round button selects its empty page, black, and a sheet or cover asked from a tab that left the screen waits for it to come back.
/// UIKit asks its delegate before it selects, so this one answers no for the last tab (the round button) and runs `act` instead; everything else still goes to SwiftUI's delegate.
/// Laid behind the `TabView`. If the bar is not found, the selection's setter still runs the action, with the flash.
struct ActionTabGate: UIViewRepresentable {
    let act: () -> Void

    func makeCoordinator() -> Delegate { Delegate() }

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        context.coordinator.act = act
        view.delegate = context.coordinator
        view.install()
    }

    /// Looks for the bar once it is in a window: the tab controller is beside this view, not above it.
    final class Probe: UIView {
        var delegate: Delegate?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // the tab controller may join the window after this view does
            Task { @MainActor [weak self] in self?.install() }
        }

        func install() {
            guard let delegate, let bar = window?.rootViewController.flatMap(Self.tabBar), bar.delegate !== delegate else { return }
            delegate.swiftUI = bar.delegate
            bar.delegate = delegate
        }

        private static func tabBar(in controller: UIViewController) -> UITabBarController? {
            (controller as? UITabBarController) ?? controller.children.lazy.compactMap(tabBar).first
        }
    }

    final class Delegate: NSObject, UITabBarControllerDelegate {
        nonisolated(unsafe) weak var swiftUI: UITabBarControllerDelegate?
        var act: () -> Void = {}

        func tabBarController(_ controller: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
            guard tab === controller.tabs.last else { return swiftUI?.tabBarController?(controller, shouldSelectTab: tab) ?? true }
            act()
            return false
        }

        override nonisolated func responds(to selector: Selector!) -> Bool { super.responds(to: selector) || swiftUI?.responds(to: selector) == true }

        override nonisolated func forwardingTarget(for selector: Selector!) -> Any? { swiftUI }
    }
}

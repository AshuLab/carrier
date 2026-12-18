#if os(iOS)
import UIKit

/// Tells a view when its window can be seen, the iPhone's `WindowVisibility`: the window is on screen (not hidden) and its scene is not in the background.
/// It says the current state when it starts, and stops watching when it is released.
/// The scene's state is followed from its notifications and never read inside one: while `willEnterForeground` is delivered `activationState` is still `.background`.
@MainActor final class SceneVisibility {
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []
    private var inBackground: Bool

    init(_ window: UIWindow, onChange: @escaping @MainActor (Bool) -> Void) {
        inBackground = window.windowScene?.activationState == .background
        let center = NotificationCenter.default
        let changes: [(Notification.Name, AnyObject?)] = [
            (UIWindow.didBecomeVisibleNotification, window), (UIWindow.didBecomeHiddenNotification, window),
            (UIScene.didEnterBackgroundNotification, window.windowScene), (UIScene.willEnterForegroundNotification, window.windowScene),
            (UIScene.didActivateNotification, window.windowScene),
        ]
        observers = changes.map { name, object in
            center.addObserver(forName: name, object: object, queue: .main) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.inBackground = Self.inBackground(after: name, was: self.inBackground)
                    onChange(window.map { $0.isHidden == false } == true && self.inBackground == false)
                }
            }
        }
        onChange(window.isHidden == false && inBackground == false)
    }

    /// Whether the scene is in the background after a notification: only the scene's own notifications move it.
    static func inBackground(after name: Notification.Name, was: Bool) -> Bool {
        switch name {
        case UIScene.didEnterBackgroundNotification: true
        case UIScene.willEnterForegroundNotification, UIScene.didActivateNotification: false
        default: was
        }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }
}
#endif

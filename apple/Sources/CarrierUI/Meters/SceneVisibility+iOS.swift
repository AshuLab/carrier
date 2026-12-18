#if os(iOS)
import UIKit

/// Tells a view when its window can be seen, the iPhone's `WindowVisibility`: the window is on screen (not hidden) and its scene is not in the background.
/// It says the current state when it starts, and stops watching when it is released.
@MainActor final class SceneVisibility {
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    init(_ window: UIWindow, onChange: @escaping @MainActor (Bool) -> Void) {
        let center = NotificationCenter.default
        let changes: [(Notification.Name, AnyObject?)] = [
            (UIWindow.didBecomeVisibleNotification, window), (UIWindow.didBecomeHiddenNotification, window),
            (UIScene.didEnterBackgroundNotification, window.windowScene), (UIScene.willEnterForegroundNotification, window.windowScene),
        ]
        observers = changes.map { name, object in
            center.addObserver(forName: name, object: object, queue: .main) { [weak window] _ in
                MainActor.assumeIsolated { onChange(window.map(Self.canBeSeen) ?? false) }
            }
        }
        onChange(Self.canBeSeen(window))
    }

    private static func canBeSeen(_ window: UIWindow) -> Bool {
        window.isHidden == false && window.windowScene?.activationState != .background
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }
}
#endif

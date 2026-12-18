#if os(macOS) // macOS only: an animation that waits for its iOS port (#2024)
import AppKit

/// Tells a view when its window can be seen. The window is kept for the life of the app and ordering it out does not stop an animation, so a view
/// that loops watches the occlusion and the closing itself. It says the current state when it starts, and stops watching when it is released.
@MainActor final class WindowVisibility {
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    init(_ window: NSWindow, onChange: @escaping @MainActor (Bool) -> Void) {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { onChange(window.occlusionState.contains(.visible)) }
            },
            center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
                MainActor.assumeIsolated { onChange(false) }
            },
        ]
        onChange(window.occlusionState.contains(.visible))
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }
}
#endif

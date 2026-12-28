import AppKit
import CarrierCore
import Observation

/// The main window's chrome now that its header is ours (`WindowHeader`) and it has no toolbar: a transparent title bar with no title, so the header is all that
/// is seen there, and the window's three buttons (close, minimize, zoom) put in the middle of the header row instead of where the system's 32 pt title bar has them.
/// AppKit lays the buttons out again as it pleases (on a resize, a change of screen, in and out of full screen), so they are put back each time
/// it moves one. In full screen the buttons are the system's own and are left as they are; `isFullScreen` tells the header,
/// which then needs no room for them.
@MainActor @Observable final class WindowChrome {
    private(set) var isFullScreen = false
    private weak var window: NSWindow?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// How deep `placeTrafficLights` is in answering its own changes.
    @ObservationIgnored private var depth = 0
    /// How many times in a row the buttons were found out of place after being set.
    @ObservationIgnored private var retries = 0
    /// Whether the window is to be see-through (`showDesktop`).
    @ObservationIgnored private var desktopShows = false

    /// Takes the window over: once, when it is made.
    func attach(to window: NSWindow) {
        self.window = window
        isFullScreen = window.styleMask.contains(.fullScreen)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        let center = NotificationCenter.default
        let places: [(Notification.Name, Bool?)] = [
            (NSWindow.didResizeNotification, nil), (NSWindow.didChangeScreenNotification, nil),
            (NSWindow.didEnterFullScreenNotification, true), (NSWindow.didExitFullScreenNotification, false),
            // AppKit puts a button back now and then with no word of it: once it is done with an event is the time to look
            (NSWindow.didUpdateNotification, nil),
        ]
        for (name, fullScreen) in places {
            observers.append(center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    if let fullScreen { self?.isFullScreen = fullScreen }
                    self?.placeTrafficLights()
                }
            })
        }
        let moved = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        for view in moved + [titlebarContainer].compactMap({ $0 }) {
            view.postsFrameChangedNotifications = true
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.placeTrafficLights() }
            })
        }
        placeTrafficLights()
        applyDesktop()
    }

    /// Lets the desktop show through the window, or not: only a window that is not opaque and has no color of its own can show the blur the main window's surface
    /// (`PanelBackground`) lays over it. Opaque again, with the system's color, when the windows are solid. Asked before the window is attached (the first frame is), it is
    /// done when it is.
    func showDesktop(_ shows: Bool) {
        desktopShows = shows
        applyDesktop()
    }

    private func applyDesktop() {
        guard let window, window.isOpaque == desktopShows else { return }
        window.isOpaque = desktopShows == false
        window.backgroundColor = desktopShows ? .clear : .windowBackgroundColor
        window.invalidateShadow()
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// The system's view that holds the title bar and, in it, the buttons.
    private var titlebarContainer: NSView? {
        var view = window?.standardWindowButton(.closeButton)?.superview
        while let current = view, String(describing: type(of: current)) != "NSTitlebarContainerView" { view = current.superview }
        return view
    }

    /// Puts the title bar as tall as twice the distance of the row's middle from the top, and the three buttons in the middle of it: the first one in line with the header's first item (`HeaderMetrics.trafficLightsLeft`), the others after it at a fixed
    /// pitch. Not in full screen: the title bar is the system's there. AppKit answers a button set in place by putting some of them back where it has them, each time with a
    /// frame change that comes here again; that is how the three end up in place (`depth` only stops it should AppKit never settle). A button set while AppKit is laying the
    /// window out is put back with no word of it, so what is still out of place is tried again on the next turn of the run loop, a few times at most.
    func placeTrafficLights() {
        guard let window, window.styleMask.contains(.fullScreen) == false, depth < 8 else { return }
        depth += 1
        defer { depth -= 1 }
        let (left, centerY) = (HeaderMetrics.trafficLightsLeft, HeaderMetrics.trafficLightsCenterY(cards: LayoutMetrics.stored().cards))
        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].compactMap { window.standardWindowButton($0) }
        func origin(_ index: Int, _ button: NSButton) -> NSPoint {
            NSPoint(x: left + CGFloat(index) * (button.frame.width + HeaderMetrics.trafficLightsGap), y: ((button.superview?.bounds.height ?? 0) - button.frame.height) / 2)
        }
        func wanted(_ container: NSView) -> NSRect {
            let height = centerY * 2
            return NSRect(x: 0, y: (container.superview?.bounds.height ?? height) - height, width: container.superview?.bounds.width ?? 0, height: height)
        }
        if let container = titlebarContainer, container.frame != wanted(container) {
            container.frame = wanted(container)
            container.layoutSubtreeIfNeeded()
        }
        for (index, button) in buttons.enumerated() where button.frame.origin != origin(index, button) { button.setFrameOrigin(origin(index, button)) }
        guard depth == 1 else { return }
        if (titlebarContainer.map { $0.frame == wanted($0) } ?? true) && buttons.enumerated().allSatisfy({ $1.frame.origin == origin($0, $1) }) {
            retries = 0
        } else if retries < 10 {
            retries += 1
            DispatchQueue.main.async { [weak self] in self?.placeTrafficLights() }
        }
    }
}

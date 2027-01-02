import ActivityKit
import AppKit
import CarrierCore

extension FleetActivityKeeper {
    /// Whether this macOS has activities of a Mac app: where it has none, Settings has no switch for them.
    nonisolated static var isOffered: Bool { if #available(macOS 27.3, *) { true } else { false } }

    /// Whether the person does not allow Carrier's activities in the system's settings.
    nonisolated static var isDenied: Bool { if #available(macOS 27.3, *) { ActivityAuthorizationInfo().areActivitiesEnabled == false } else { false } }

    /// nil where no activity of the system may start: before macOS 27.3, and in a run that is not the person's (`showsRealActivity`).
    static let shared: FleetActivityKeeper? = {
        guard #available(macOS 27.3, *), showsRealActivity(CommandLine.arguments) else { return nil }
        return FleetActivityKeeper(system: SystemFleetActivity())
    }()

    /// A fixture shows none unless it is asked for with `--fixture-live-activity`; a self-test and a smoke run never do.
    nonisolated static func showsRealActivity(_ arguments: [String]) -> Bool {
        if arguments.contains("--selftest") || arguments.contains("--smoke-window") { return false }
        return arguments.contains("--fixture") == false || arguments.contains("--fixture-live-activity")
    }

    /// Follows the switch of Settings › Notifications, its Reset included, and "Tell states apart by shape" of Settings › Appearance.
    func followSwitch() {
        turn(on: AppPreferences().showsFleetActivity)
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.turn(on: AppPreferences().showsFleetActivity)
                self?.lookAtSettings()
            }
        }
    }

    /// Follows the app's windows. macOS counts any of them, covered whole by others too, and not a minimized one, a closed one or those of a hidden app.
    /// The occlusion is not the answer, only the news: it changes when a window opens, comes back from the Dock or from another space, and when the app is shown again.
    func followWindows() {
        let names = [
            NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification, NSWindow.didDeminiaturizeNotification,
            NSApplication.didHideNotification, NSApplication.didUnhideNotification,
        ]
        follow(names, of: .default)
        // with the screen locked or asleep, or the person in another space or account, macOS counts no window; a covered one has no occlusion to change when that ends
        follow([NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification], of: NSWorkspace.shared.notificationCenter)
        follow([Notification.Name("com.apple.screenIsUnlocked")], of: DistributedNotificationCenter.default())
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wake() }
        }
        lookAtWindows()
        lookAgain()
    }

    private func follow(_ names: [Notification.Name], of center: NotificationCenter) {
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.lookAtWindows()
                    self?.lookAgain()
                }
            }
        }
    }

    /// Once, a second after the news: macOS refuses an activity for some 80 ms after a window opens, and nothing says when it has learned of it.
    private func lookAgain() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.lookAtWindows() }
    }

    private func lookAtWindows() {
        // the menu bar item and the floating panels are windows too: only one with a title bar is the app's
        windows(onScreen: NSApp.isHidden == false && NSApp.windows.contains { $0.isVisible && $0.isMiniaturized == false && $0.styleMask.contains(.titled) })
    }
}

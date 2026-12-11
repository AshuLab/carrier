import CarrierCore

extension KeepAwakeController {
    /// The app's one controller: IOKit's assertions, a Carbon hot key and the notification hub.
    static let shared = KeepAwakeController(assertion: SystemKeepAwakeAssertion(), shortcuts: SystemGlobalShortcut(), notifications: AppNotifications.hub)
}

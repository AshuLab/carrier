import SwiftUI

/// What the screens inside a tab ask of the app's shell (the floating tab bar): they cannot reach it, so they call these.
struct ShellActions {
    /// Goes to the Servers tab, on that server's page when an id is given.
    var openServers: (String?) -> Void = { _ in }
    /// Opens the New session sheet.
    var newSession: () -> Void = {}
}

extension EnvironmentValues {
    @Entry var shell = ShellActions()
}

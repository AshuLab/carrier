import CarrierCore
import SwiftUI

extension EnvironmentValues {
    /// Opens a session or a provider run by the navigation of the sessions' stack: what a tap on a row of the list or on a card of the feed does. The feed's rows are drawn in cells, which no `NavigationLink` reaches, so the stack hands the way down here.
    @Entry var openSession: (SessionKey) -> Void = { _ in }
}

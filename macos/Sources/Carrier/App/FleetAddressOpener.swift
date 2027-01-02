import AppKit
import CarrierCore

/// Opens what an address of the app names (`FleetAddress`): the click on the Fleet activity, or any other app that asks for one.
@MainActor final class FleetAddressOpener {
    static let shared = FleetAddressOpener()

    /// This app's own scheme: Carrier Dev's is another.
    let scheme = FleetAddress.scheme(ofBundle: Bundle.main.bundleIdentifier)
    /// The engine's last state; nil until the first one, when nothing says yet which epics there are.
    private var state: ConnectionState?
    /// Asked for before that.
    private var waiting: URL?
    /// An address came since the app was launched, whatever it says. macOS hands over the one that launches the app before `applicationDidFinishLaunching`, so before the engine's first state.
    private(set) var wasAsked = false

    func open(_ url: URL) {
        wasAsked = true
        guard let state else { return waiting = url }
        let known = FleetModel.shared.shown(state)?.snapshot
        switch fleetDestination(FleetAddress(url, scheme: scheme), in: known) {
        case .window: WindowController.shared.open()
        case .fleet: WindowController.shared.show(.carrier)
        case .epic(let epic): WindowController.shared.show(.epic(repo: epic.repo, issue: epic.issue))
        case .browser(let pull): NSWorkspace.shared.open(pull)
        }
    }

    func hear(_ state: ConnectionState) {
        self.state = state
        if let url = waiting {
            waiting = nil
            open(url)
        }
    }
}

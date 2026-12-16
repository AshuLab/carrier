import CarrierCore
import CarrierUI
import SwiftUI

/// The Fleet home while Fleet is not running (or not answered yet): what happened and the button that starts it. When something is missing the button is off and one line says what, with the way to
/// Settings (with no `engine.json` the setup is the page instead, `FleetSetupView`).
struct StoppedView: View {
    let state: ConnectionState?
    let openSettings: () -> Void
    @ObservedObject private var setup = SetupController.shared

    var body: some View {
        // the content is at least as tall as the window, so it sits in the middle both ways and scrolls only when it does not fit
        GeometryReader { window in
            ScrollView {
                EmptyStateView(icon: icon, title: title, line: line)
                    .footer {
                        if state == .stopped {
                            VStack(spacing: Tokens.Space.s14) {
                                StartCarrierButton()
                                missing
                            }
                        }
                    }
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, minHeight: window.size.height)
            }
        }
    }

    private var icon: AppIcon { state == nil ? .bolt : state == .stopped ? .power : .warning }

    private var title: String { state == nil ? Copy.lifecycleConnecting() : state?.menuLine() ?? "" }

    private var line: String {
        switch state {
        case nil: Copy.lifecycleLooking()
        case .stopped?: Copy.lifecycleStoppedHint()
        case .incompatible(let update?)?: update
        default: Copy.lifecycleVersionsDiffer()
        }
    }

    /// Why the button is off, when it is: a program that is missing (the readiness banner's text and the way to the Server page), else what the setup left unchosen and the way to the page that chooses it.
    @ViewBuilder private var missing: some View {
        let banner = readinessBanner(missing: setup.missing, detecting: setup.detecting)
        if banner.state == .ready {
            if case .stoppedMissing(let reasons) = FleetModel.shared.state(.stopped), let reason = reasons.first(where: { fleetMissingSentence($0) != nil }), let page = fleetMissingPage(reason) {
                VStack(spacing: Tokens.Space.s8) {
                    Label(fleetMissingSentence(reason) ?? "", icon: .warningFilled).font(.callout).foregroundStyle(.orange)
                    Button(Copy.lifecycleOpenSettings()) { WindowController.shared.showSettings(page) }.buttonStyle(.carrier())
                }
            }
        } else {
            VStack(spacing: Tokens.Space.s8) {
                Label(banner.title, icon: banner.state == .detecting ? .search : .warningFilled)
                    .font(.callout).foregroundStyle(.orange)
                if banner.state == .missing {
                    Button(Copy.lifecycleOpenSettings(), action: openSettings).buttonStyle(.carrier())
                }
            }
        }
    }
}

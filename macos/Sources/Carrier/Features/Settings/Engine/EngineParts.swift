import AppKit
import CarrierCore
import CarrierUI
import SwiftUI

// The pieces of the Engine page and of the readiness banner over the pages that fix what Carrier is missing.

struct ReadinessBannerView: View {
    let banner: ReadinessBanner
    let detecting: Bool
    let detectAgain: () -> Void

    var body: some View {
        AlertView(.warning, title: banner.title, line: banner.detail)
            .media { if banner.state == .detecting { ProgressView().controlSize(.small) } }
            .actions { Button(Copy.engineDetect(), action: detectAgain).disabled(detecting) }
    }
}

/// The buttons of the `carrier` row: choose another one (a path as chosen; a `.ts` or `.js` one runs under `node`), and go back to the one the app finds by itself.
struct CarrierChoice: View {
    @ObservedObject var setup: SetupController
    let offersDefault: CarrierSource?

    var body: some View {
        HStack(spacing: Tokens.Space.s8) {
            if let offersDefault {
                Button { setup.carrierOverride = "" } label: { Text(offersDefault == .embedded ? Copy.engineUseEmbedded() : Copy.engineUseHomebrew()) }
                    .buttonStyle(CarrierButtonStyle())
            }
            Button { choose() } label: { Text(Copy.engineUseAnother()) }
                .buttonStyle(CarrierButtonStyle())
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = Copy.engineChoose()
        if panel.runModal() == .OK, let url = panel.url { setup.carrierOverride = url.path }
    }
}

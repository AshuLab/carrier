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
        let tint: Color = banner.state == .ready ? .green : .orange
        HStack(spacing: Tokens.Space.s12) {
            if banner.state == .detecting {
                ProgressView().controlSize(.small)
            } else {
                StatusDot(found: banner.state == .ready)
            }
            VStack(alignment: .leading, spacing: Tokens.Space.s1) {
                Text(banner.title).fontWeight(.semibold)
                Text(banner.detail).scaledFont(11).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Button(action: detectAgain) { Text(Copy.engineDetect()) }
                .buttonStyle(SecondaryCapsuleButtonStyle()).disabled(detecting)
        }
        .padding(.horizontal, Tokens.Space.s14).padding(.vertical, Tokens.Space.s12)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.panel).fill(tint.opacity(0.13)))
        .accessibilityElement(children: .combine)
    }
}

/// The round check or exclamation mark in front of a banner or a row.
struct StatusDot: View {
    let found: Bool

    var body: some View {
        Glyph(found ? .check : .exclamation, size: 11, bold: true).foregroundStyle(.white)
            .frame(width: 18, height: 18)
            .background(Circle().fill(found ? Color.green : Color.orange))
            .accessibilityElement(children: .ignore).accessibilityLabel(found ? Copy.engineFound() : Copy.engineNotFound())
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
                    .buttonStyle(SecondaryCapsuleButtonStyle())
            }
            Button { choose() } label: { Text(Copy.engineUseAnother()) }
                .buttonStyle(SecondaryCapsuleButtonStyle())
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

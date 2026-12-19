import CarrierCore
import SwiftUI

enum Tailscale {
    /// The Tailscale app when it is installed, else its page in the App Store.
    @MainActor static func open(orElse openURL: OpenURLAction) {
        guard let app = URL(string: "tailscale://"), let store = URL(string: "https://apps.apple.com/app/tailscale/id1470499037") else { return }
        UIApplication.shared.open(app) { opened in
            if opened == false { openURL(store) }
        }
    }
}

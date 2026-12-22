import CarrierCore
import Darwin
import SwiftUI

enum Tailscale {
    /// The Tailscale app when it is installed, else its page in the App Store.
    @MainActor static func open(orElse openURL: OpenURLAction) {
        guard let app = URL(string: "tailscale://"), let store = URL(string: "https://apps.apple.com/app/tailscale/id1470499037") else { return }
        UIApplication.shared.open(app) { opened in
            if opened == false { openURL(store) }
        }
    }

    /// Whether a VPN interface (`utun`) has an address of Tailscale's ranges. iOS tells an app nothing of another's VPN, so this is a guess from what the network has: it says, it never blocks.
    /// In fixture mode `--fixture-tailscale off` says off.
    static func isOn(fixture: Bool = false) -> Bool {
        if fixture, let at = CommandLine.arguments.firstIndex(of: "--fixture-tailscale"), CommandLine.arguments.indices.contains(at + 1) { return CommandLine.arguments[at + 1] != "off" }
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return false }
        defer { freeifaddrs(list) }
        return sequence(first: first, next: { $0.pointee.ifa_next }).contains { entry in
            guard entry.pointee.ifa_flags & UInt32(IFF_UP) != 0, String(cString: entry.pointee.ifa_name).hasPrefix("utun"), let address = entry.pointee.ifa_addr else { return false }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return false }
            return isTailscaleAddress(String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self))
        }
    }
}

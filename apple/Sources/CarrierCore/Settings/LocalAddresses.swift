import Foundation

/// This Mac's IPv4 address on the local network (Wi-Fi or Ethernet), for the SSH line a device on the same network types; nil without one. Loopback, link-local and Tailscale's (100.64.0.0/10) are not it.
public func lanIPv4Address() -> String? {
    var first: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&first) == 0, let start = first else { return nil }
    defer { freeifaddrs(first) }
    var found: [(name: String, address: String)] = []
    for pointer in sequence(first: start, next: { $0.pointee.ifa_next }) {
        let entry = pointer.pointee
        guard let sockaddr = entry.ifa_addr, sockaddr.pointee.sa_family == UInt8(AF_INET), entry.ifa_flags & UInt32(IFF_UP) != 0, entry.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(sockaddr, socklen_t(sockaddr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
        let address = String(cString: host)
        if isLANAddress(address) { found.append((String(cString: entry.ifa_name), address)) }
    }
    // en0 is the Wi-Fi or the built-in Ethernet: the one a person means; any other interface after it
    return (found.first { $0.name == "en0" } ?? found.first)?.address
}

/// Whether an IPv4 address is one of a local network: not loopback, not link-local (169.254), not Tailscale's range.
public func isLANAddress(_ address: String) -> Bool {
    let parts = address.split(separator: ".").compactMap { Int($0) }
    guard parts.count == 4 else { return false }
    if parts[0] == 127 || (parts[0] == 169 && parts[1] == 254) || (parts[0] == 100 && (64...127).contains(parts[1])) { return false }
    return true
}

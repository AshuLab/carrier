import Foundation

extension FixtureServer {
    /// The three requests of the allowed hosts, in memory: every host is taken as reachable. nil for any other request.
    func allowedHostsReply(_ id: Int, _ request: [String: Any]) -> Data? {
        let command = request["cmd"] as? String ?? ""
        guard ["allowedHosts", "allowHost", "removeAllowedHost"].contains(command) else { return nil }
        return locked {
            if let serverId = request["serverId"] as? String {
                allowedHosts.removeAll { $0["serverId"] as? String == serverId }
                if command == "allowHost" {
                    allowedHosts.append(["serverId": serverId, "name": request["name"] ?? "", "address": request["address"] ?? "", "hasToken": request["token"] != nil])
                }
            }
            return Self.answer(id, ["hosts": allowedHosts])
        }
    }
}

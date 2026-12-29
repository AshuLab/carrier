import Foundation

private let allowedHostCommands = ["allowedHosts", "allowHost", "removeAllowedHost"]

extension FixtureServer {
    /// The three requests of the allowed hosts, in memory, over the list a fixture server holds. Every host is taken as reachable but "build-box", which no server reaches, and those this one is told it cannot (`cannotReach`), to see what the app says then.
    /// nil for any other request; a `refusal` is the code and the words it is refused with.
    static func allowedHosts(_ request: [String: Any], in hosts: inout [[String: Any]], cannotReach: [String] = []) -> (hosts: [[String: Any]], refusal: (code: String, text: String)?)? {
        let command = request["cmd"] as? String ?? ""
        guard allowedHostCommands.contains(command) else { return nil }
        if command == "allowHost", let name = request["name"] as? String, name == "build-box" || cannotReach.contains(name) { return (hosts, ("host.unreachable", "That host does not answer at this address")) }
        if let serverId = request["serverId"] as? String {
            hosts.removeAll { $0["serverId"] as? String == serverId }
            if command == "allowHost" {
                hosts.append(["serverId": serverId, "name": request["name"] ?? "", "address": request["address"] ?? "", "hasToken": request["token"] != nil])
            }
        }
        return (hosts, nil)
    }

    func allowedHostsReply(_ id: Int, _ request: [String: Any]) -> Data? {
        guard let reply = locked({ Self.allowedHosts(request, in: &allowedHosts) }) else { return nil }
        if let refusal = reply.refusal { return Self.refused(id, refusal.code, refusal.text) }
        return Self.answer(id, ["hosts": reply.hosts])
    }
}

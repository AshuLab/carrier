import Foundation
import Testing

// The app has no server in use (docs/adr/server/0080): whatever acts names its host. The behavior is tested where each piece lives (the host rule, the sheet's hosts, the sidebar's +, the palette's start,
// the attachments, the registry's file); what is left to read from the source is that nothing of the old idea is still there, in the library or in the app.

private func lines(in target: String) throws -> [(file: String, number: Int, text: String)] {
    let paths = testPaths()
    let root = (target == "Carrier" ? paths.sources : paths.appleSources).appendingPathComponent(target)
    var found: [(String, Int, String)] = []
    for file in try swiftFiles(under: root, minimum: 100) where file.lastPathComponent.hasSuffix(".generated.swift") == false {
        let text = try String(contentsOf: file, encoding: .utf8)
        for (index, line) in text.components(separatedBy: "\n").enumerated() { found.append((file.lastPathComponent, index + 1, line)) }
    }
    return found
}

private let sources = ["Carrier", "CarrierCore"]

/// What names the server in use, or builds a client or a model that goes to one without being told which host.
private let markers: [(pattern: String, what: String)] = [
    (#"\binUseId\b"#, "inUseId"),
    (#"(HostConnections|AllSessions|connections|hosts|all)\.(shared\.)?inUse\b"#, "the host in use of the connections or of the sessions"),
    (#"\b(ServerRegistry\.shared|registry)\.(active|activeIsLocal)\b"#, "the active server of the registry"),
    (#"\bactiveIsLocal\b"#, "activeIsLocal"),
    (#"\baddress\(for:"#, "the registry's address for the active server"),
    (#"\.select\(\.(thisMac|remote)"#, "choosing a server"),
    (#"\bProjectsModel\.shared\b"#, "the projects of the server in use"),
    (#"\bModelCatalog\.shared\b"#, "the models of the server in use"),
    (#"\bSessionsClient\(\)"#, "a client with the default address"),
    (#"\bisChosen\b.*\bServerRow\b|\bServerRow\b.*\bisChosen\b"#, "the chosen mark of a server row"),
    (#"(?i)server in use"#, "the words `server in use`"),
]

@Test(arguments: sources) func nothingOfTheServerInUseIsLeftInTheSources(target: String) throws {
    for (pattern, what) in markers {
        let regex = try Regex(pattern)
        for line in try lines(in: target) where line.text.contains(regex) {
            Issue.record("\(target)/\(line.file):\(line.number) holds \(what): \(line.text.trimmingCharacters(in: .whitespaces))")
        }
    }
}

@Test func theNewSessionHostRuleAndTheSheetsHostsAreTheOnlyPlacesThatChooseAHost() throws {
    let app = try lines(in: "Carrier")
    // the sheet in Add project mode has no host select: its only host comes from `projectSheetHosts`, and nothing of it picks a registry host
    let sheet = app.filter { $0.file.hasPrefix("AddProject") }
    #expect(sheet.contains { $0.text.contains("projectSheetHosts(mode:") })
    #expect(sheet.contains { $0.text.contains("SessionsClient(") || $0.text.contains(".select(") } == false)
    #expect(sheet.contains { $0.text.contains("hosts.showsHostSelect") })
    // the sidebar's + names the host of its group
    #expect(app.contains { $0.file == "SessionsSidebarView.swift" && $0.text.contains("hostForNewSession(in:") })
}

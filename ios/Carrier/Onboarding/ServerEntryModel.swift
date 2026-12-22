import CarrierCore
import Observation
import SwiftUI

/// What the server step has and says: the address, the name and icon, the token when one is asked, and the last thing the entry decided. The decision itself is `CarrierCore`'s `ServerEntry`.
@MainActor @Observable final class ServerEntryModel {
    /// What the last try said, shown under the fields; nil while the person is still typing.
    enum Problem: Equatable {
        case needsToken(wrong: Bool)
        case blocked
        case noAnswer
        case unexpectedStatus(Int)
        case differentVersion(ProtocolMatch, ServerInfo?)
        case invalid(ServerProblem)
        case notKept
    }

    /// The icons the step offers, the first of them the default.
    static let icons: [HostIcon] = [.desktop, .server, .drive, .cloud, .chip, .carrier]

    var address = ""
    var name = ""
    var icon: HostIcon = icons[0]
    /// What the person typed, or what a code carried.
    var token = ""
    private(set) var problem: Problem?
    private(set) var checking = false
    /// The server the last try kept, when it did.
    private(set) var added: ServerRecord?
    /// Camera refused, or no scanner on this device (the Simulator): the step says so and typing stays.
    var scanProblem: ScanProblem?
    /// Counts the tries that ended well or badly, for the haptics.
    private(set) var outcomes = 0

    enum ScanProblem: Equatable { case refused, unavailable }

    var asksForToken: Bool {
        if case .needsToken = problem { true } else { false }
    }

    var canAdd: Bool { checking == false && address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false && (asksForToken == false || token.isEmpty == false) }

    /// A server code's link, scanned or pasted, or an address: a link fills the address and the token it carries, anything else is the address.
    func fill(_ text: String) {
        problem = nil
        if let code = ServerCode(link: text) {
            address = code.url
            token = code.token ?? ""
        } else {
            address = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// A code was scanned: it is read and the server is looked at at once.
    func scanned(_ link: String, entry: ServerEntry = ServerEntry()) async {
        fill(link)
        await add(entry: entry)
    }

    /// Leaves what the last try said, and the token typed for it.
    func dismiss() {
        problem = nil
        token = ""
    }

    func edited() {
        if problem != nil, asksForToken == false { problem = nil }
    }

    func add(entry: ServerEntry = ServerEntry()) async {
        guard canAdd else { return }
        let hadToken = token.isEmpty == false
        checking = true
        defer { checking = false }
        let result = await entry.enter(address, token: token, name: name.trimmingCharacters(in: .whitespacesAndNewlines), icon: icon)
        outcomes += 1
        switch result {
        case .added(let record), .updated(let record): added = record; problem = nil
        case .needsToken: problem = .needsToken(wrong: hadToken)
        case .blocked: problem = .blocked
        case .noAnswer: problem = .noAnswer
        case .unexpectedStatus(let status): problem = .unexpectedStatus(status)
        case .differentVersion(let match, let info): problem = .differentVersion(match, info)
        case .invalid(let reason): problem = .invalid(reason)
        case .notKept: problem = .notKept
        }
    }

    var succeeded: Bool { added != nil }
}

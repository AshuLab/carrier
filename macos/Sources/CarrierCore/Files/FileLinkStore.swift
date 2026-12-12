import Foundation
import Observation

// The names of a conversation that are a link (docs/specs/file-explorer.md, "File links"): which of them the session's host has, asked in batches and remembered,
// and what a click on one does. The app never looks at this Mac's disk to tell (docs/adr/app/0093).

/// What a click on a link does.
public enum FileLinkAction: Equatable, Sendable {
    /// Open it in the file explorer, at its line: it is inside the session's folder.
    case explorer(path: String, line: Int?, folder: Bool)
    /// Show it in Finder.
    case reveal(URL)
    /// Open it with the app this Mac has for it.
    case open(URL)
}

/// Whether a host's answer is a link to draw: anything inside the session's folder is, for any host, and anything outside only on This Mac, where Finder can show it.
public func isFileLink(_ link: SessionLink, host: String) -> Bool { link.inside || host == ServerChoice.thisMacID }

/// What a click on a link does, or nil when there is no link. Inside the session's folder a click opens the explorer, on any host. On This Mac ⌥-click shows any link
/// in Finder, ⌘-click does what it did before the explorer (`fileClick`: opens what cannot run, shows the rest) and a click on a path outside the folder shows it in Finder.
/// `folder` is the session's folder on this Mac, which the path of a link inside it is relative to.
public func fileLinkAction(_ link: SessionLink, host: String, folder: String?, option: Bool, command: Bool, click: (URL, Bool) -> FileClick = { fileClick($0, command: $1) }) -> FileLinkAction? {
    guard isFileLink(link, host: host) else { return nil }
    let url: URL?
    if host != ServerChoice.thisMacID {
        url = nil
    } else if link.inside {
        url = folder.flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: link.path.isEmpty ? $0 : $0 + "/" + link.path).standardizedFileURL : nil }
    } else {
        url = URL(fileURLWithPath: link.path).standardizedFileURL
    }
    if let url, option { return .reveal(url) }
    if let url, command { return click(url, true) == .open ? .open(url) : .reveal(url) }
    if link.inside { return .explorer(path: link.path, line: link.line, folder: link.kind == .folder) }
    return url.map(FileLinkAction.reveal)
}

/// The link a name is drawn with: a URL of its own that no browser opens, which says the name, so a click finds what the host answered for it.
public func fileLinkURL(_ name: String) -> URL {
    var parts = URLComponents()
    parts.scheme = "carrier-file"
    parts.host = "name"
    parts.queryItems = [URLQueryItem(name: "n", value: name)]
    return parts.url ?? URL(fileURLWithPath: "/")
}

/// The name a link of `fileLinkURL` says; nil for any other link.
public func fileLinkName(_ url: URL) -> String? {
    guard url.scheme == "carrier-file", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    return parts.queryItems?.first { $0.name == "n" }?.value
}

/// The links of one session: each name the conversation shows is asked of the host once, together with the others its message shows, and remembered. A name that was not
/// there is asked again when a turn ends (`turnEnded`), since the agent may have made the file since.
@MainActor @Observable public final class FileLinks {
    /// What the host has, by the name as the agent wrote it. Only a name that is there is in it, so only an answer that makes a link redraws a message.
    public private(set) var found: [String: SessionLink] = [:]

    @ObservationIgnored private let hosts: SessionHosts
    @ObservationIgnored private let key: SessionKey
    /// Every name asked or on its way, and those among them the host has not.
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var absent: Set<String> = []
    @ObservationIgnored private var queue: [String] = []
    @ObservationIgnored private var flushing = false

    public init(hosts: @escaping SessionHosts, key: SessionKey) { (self.hosts, self.key) = (hosts, key) }

    /// The link a name is, if the host has said so; a name not asked yet is asked with those that are asked in the same pass of drawing.
    public func link(for name: String) -> SessionLink? {
        if let known = found[name] { return known }
        if asked.contains(name) == false { want(name) }
        return nil
    }

    /// The turn ended: the names that were not there are asked again.
    public func turnEnded() {
        guard absent.isEmpty == false else { return }
        let again = absent.sorted()
        absent = []
        queue += again
        schedule()
    }

    /// Asks for the names now, and answers when the host has.
    public func ask(_ names: [String]) async {
        let fresh = names.filter { asked.contains($0) == false }
        asked.formUnion(fresh)
        await send(fresh)
    }

    private func want(_ name: String) {
        asked.insert(name)
        queue.append(name)
        schedule()
    }

    /// One request for everything wanted by the end of the pass of drawing that wanted it.
    private func schedule() {
        guard flushing == false else { return }
        flushing = true
        Task { [weak self] in await self?.flush() }
    }

    private func flush() async {
        flushing = false
        let names = queue
        queue = []
        await send(names)
    }

    private func send(_ names: [String]) async {
        var rest = names[...]
        while rest.isEmpty == false {
            let batch = Array(rest.prefix(SessionLink.most))
            rest = rest.dropFirst(batch.count)
            let answer = await asking(batch)
            guard answer.isEmpty == false else {
                absent.formUnion(batch)
                continue
            }
            var merged = found
            for link in answer { merged[link.name] = link }
            found = merged
            absent.formUnion(batch.filter { merged[$0] == nil })
        }
    }

    /// A host that does not answer, or does not know the request, has no links: the names are asked again at the end of the turn.
    private func asking(_ names: [String]) async -> [SessionLink] {
        guard let host = hosts(key) else { return [] }
        do {
            return try await host.sessionLinks(key.id, names: names)
        } catch {
            // a host that is down or older, a folder that is gone and a session still preparing are states the panel says; a failure of the host's own is told here
            if case .failed = FilesProblem.reading(error, atRoot: false) { NSLog("Carrier: the host could not say which names of a conversation are files: %@", String(describing: error)) }
            return []
        }
    }
}

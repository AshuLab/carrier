import Foundation

/// The addresses the Mac app answers to, which the Fleet activity's button and click open (docs/macos/fleet-activity.md#its-addresses).
/// Any web page or app can open one, so an address only names something the app may already list: it carries no order, no text to show and no link to follow.
public enum FleetAddress: Codable, Hashable, Sendable {
    /// `<scheme>://fleet`
    case home
    /// `<scheme>://epic/<owner>/<repository>/<issue>`
    case epic(repo: String, issue: Int)
    /// `<scheme>://pull/<owner>/<repository>/<issue>`: the pull request of that epic, whose number is the engine's to say.
    case pullRequest(repo: String, issue: Int)

    /// The scheme is the app's own identifier, so Carrier and Carrier Dev never open each other's, and neither takes the `carrier` of the server code the iPhone scans.
    /// The extension's identifier is the app's with an ending (`build-app.sh`); "" for a process with none, which answers to nothing.
    public static func scheme(ofBundle identifier: String?) -> String {
        let (id, ending) = (identifier ?? "", ".fleet-activity")
        return id.hasSuffix(ending) ? String(id.dropLast(ending.count)) : id
    }

    /// nil for anything that is not exactly one of the three: another scheme, a part more or less, a query, a percent-encoded character, a number that is no issue.
    public init?(_ url: URL, scheme: String) {
        let (text, start) = (url.absoluteString, scheme + "://")
        guard scheme.isEmpty == false, text.utf8.count <= 400, text.hasPrefix(start) else { return nil }
        let rest = text.dropFirst(start.count)
        if rest == "fleet" {
            self = .home
            return
        }
        guard let parts = rest.wholeMatch(of: #/(epic|pull)/([^/]+/[^/]+)/([1-9][0-9]{0,8})/#), Self.isRepo(parts.2), let issue = Int(parts.3) else { return nil }
        self = parts.1 == "epic" ? .epic(repo: String(parts.2), issue: issue) : .pullRequest(repo: String(parts.2), issue: issue)
    }

    /// nil without a scheme, or when what it names cannot be said in an address.
    public func url(scheme: String) -> URL? {
        let rest = switch self {
        case .home: "fleet"
        case .epic(let repo, let issue): "epic/\(repo)/\(issue)"
        case .pullRequest(let repo, let issue): "pull/\(repo)/\(issue)"
        }
        return URL(string: "\(scheme)://\(rest)").flatMap { Self($0, scheme: scheme) == self ? $0 : nil }
    }

    /// `owner/name` as GitHub writes them, which need no encoding.
    static func isRepo(_ text: some StringProtocol) -> Bool {
        let names = text.split(separator: "/", omittingEmptySubsequences: false)
        return names.count == 2 && names.allSatisfy { $0 != "." && $0 != ".." && String($0).wholeMatch(of: #/[A-Za-z0-9_.\-]{1,100}/#) != nil }
    }
}

/// What the app does with an address.
public enum FleetDestination: Equatable, Sendable {
    /// The window as it was, for an address that says nothing the app knows.
    case window
    case fleet
    case epic(EpicRef)
    case browser(URL)
}

/// Where `address` leads, given what the app lists: nil is one it could not read, and an epic that is not in `snapshot` is as good as that.
/// The pull request's web address is made of what the engine said of the epic, and one with no pull request opens in Carrier.
public func fleetDestination(_ address: FleetAddress?, in snapshot: PanelSnapshot?) -> FleetDestination {
    switch address {
    case nil: return .window
    case .home: return .fleet
    case .epic(let repo, let issue):
        return snapshot?.subject(repo: repo, issue: issue) == nil ? .window : .epic(EpicRef(repo: repo, issue: issue))
    case .pullRequest(let repo, let issue):
        guard let subject = snapshot?.subject(repo: repo, issue: issue) else { return .window }
        if case .finished(let done) = subject, let pull = donePullURL(done).flatMap(browserURL) { return .browser(pull) }
        return .epic(EpicRef(repo: repo, issue: issue))
    }
}

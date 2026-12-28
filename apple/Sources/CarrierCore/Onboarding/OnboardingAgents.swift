import Foundation

// What the agents step of the first-run flow shows, from what This Mac's server says of the agents (`providersPage`, as the Providers page reads it).

/// What the This Mac server answered about the agents.
public enum OnboardingAgentsAnswer: Equatable {
    case checking
    /// The server could not be started or did not answer, which is not "not installed".
    case unavailable
    case reply(HostProviders)
}

public struct OnboardingAgents: Equatable {
    public enum Situation: Equatable, Sendable { case looking, noAnswer, choose, signIn, install }

    public var situation: Situation
    /// The ones a session can start with. One whose login nobody could read, or that no account has yet, is not in the way.
    public var ready: [ProviderTool] = []
    public var signedOut: [ProviderTool] = []
    /// The ones that are not on this Mac.
    public var others: [ProviderTool] = []
    /// The local servers that are running with a model to offer.
    public var servers: [ProviderServer] = []

    /// A `providers.json` that does not match leaves no accounts to read, so it is the server's answer that is missing.
    public init(_ answer: OnboardingAgentsAnswer) {
        switch answer {
        case .checking: situation = .looking
        case .unavailable: situation = .noAnswer
        case .reply(let reply) where reply.problem != nil: situation = .noAnswer
        case .reply(let reply):
            let page = providersPage(reply)
            ready = page.tools.filter { [.ready, .unknown, .foundNotAdded].contains($0.status) }
            signedOut = page.tools.filter { $0.status == .signedOut }
            others = page.tools.filter { $0.status == .missing } + page.others
            servers = page.servers.filter { $0.running && $0.models.isEmpty == false }
            situation = ready.isEmpty == false ? .choose : signedOut.isEmpty == false ? .signIn : .install
        }
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let which: Copy.OnboardingAgentsTitle = switch situation {
        case .looking: .looking
        case .noAnswer: .noAnswer
        case .choose: .choose
        case .signIn: .signIn
        case .install: .install
        }
        return Copy.onboardingAgentsTitle(which: which, bundle: bundle, locale: locale)
    }

    public func lead(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        let which: Copy.OnboardingAgentsLead = switch situation {
        case .looking: .looking
        case .noAnswer: .noAnswer
        case .choose: ready.count == 1 ? .one : .choose
        case .signIn: .signIn
        case .install: .install
        }
        return Copy.onboardingAgentsLead(which: which, bundle: bundle, locale: locale)
    }
}

extension ProviderTool {
    /// The account that needs its person to sign in.
    public var signedOutAccount: ProviderAccount? { accounts.first { $0.state == .signedOut } }

    /// The line that signs it in, as a person would type it: Terminal gets every word in quotes (`providerCommand`), and here only one that needs them keeps them.
    public var signInLine: String? {
        guard let account = signedOutAccount, let line = try? providerCommand(.signIn, harness: id, command: account.command, configDir: account.configDir) else { return nil }
        return line.replacing(#/'([A-Za-z0-9_.\/-]+)'/#) { String($0.output.1) }
    }

    /// The account a new session opens on when this agent is chosen; an agent that no account has yet gets one of its own name.
    var startAccount: String { (accounts.first { $0.state == .ready } ?? accounts.first { $0.state == .unknown })?.name ?? id }
}

/// The agents that take a local server's models, "Claude, Codex and OpenCode".
public func onboardingLocalDetail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let names = localModelAgents.map { id in harnesses.first { $0.id == id }?.title ?? id }
    return Copy.onboardingLocalDetail(agents: names.formatted(.list(type: .and).locale(locale)), bundle: bundle, locale: locale)
}

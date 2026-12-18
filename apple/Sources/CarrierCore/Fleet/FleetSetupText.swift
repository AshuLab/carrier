import Foundation

// What Fleet's setup says (docs/adr/0088): the names of identities and accounts, the summary, the notice that Finish's outcome becomes and the words of Start Fleet's item.
// Pure functions of the draft, the facts and the state: the wizard's views only draw them.

/// The GitHub App page that says how to make a bot: a fixed address, never one the host gives.
public let githubAppGuideURL = URL(string: "https://github.com/AshuLab/agent-forge/blob/main/docs/github-app.md")!

extension FleetFacts {
    /// What a role signs as, in a sentence: the `gh` login, or the bot's name.
    public func name(of identity: FleetIdentity) -> String {
        switch identity {
        case .gh: login ?? "gh"
        case .bot(let name): name
        }
    }

    /// The identity as a menu offers it: "Me · login", or the bot with its App id when the registry has one.
    public func option(_ identity: FleetIdentity, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch identity {
        case .gh: login.map { Copy.fleetSetupMeTitle(login: $0, bundle: bundle, locale: locale) } ?? Copy.fleetSetupMeNoLoginOption(bundle: bundle, locale: locale)
        case .bot(let name):
            forge.agents.first { $0.name == name }?.appId.map { "\(name) · \(Copy.identitiesAppId(id: $0, bundle: bundle, locale: locale))" } ?? name
        }
    }

    /// The name the person gave an account, else its name in `providers.json`.
    public func title(ofAccount name: String) -> String { accounts.first { $0.name == name }?.title ?? name }
}

/// One line of the summary: what it is about, what was chosen and whether it is in order (a mark, besides the words, says so).
public struct FleetSummaryRow: Equatable, Identifiable, Sendable {
    public let title: String
    public let detail: String
    public let ready: Bool

    public var id: String { title }
}

extension FleetDraft {
    /// The draft after the facts changed (the person signed in, made a bot, added a project, the app came forward): one nobody has touched starts again from the new defaults, which may open in another
    /// mode; one that was touched keeps what is still possible (`reconciled(with:)`).
    public func following(_ facts: FleetFacts, touched: Bool) -> FleetDraft { touched ? reconciled(with: facts) : Self.defaults(facts) }

    /// The roles an identity signs, as the list of available identities says them: "Author, Reviewer", or "No role".
    public func roles(of identity: FleetIdentity, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        var names: [String] = []
        if idAuthor == identity { names.append(Copy.fleetSetupRoleAuthor(bundle: bundle, locale: locale)) }
        if idReviewer == identity { names.append(Copy.fleetSetupRoleReviewer(bundle: bundle, locale: locale)) }
        if lead && idLead == identity { names.append(Copy.fleetSetupLeadTitle(bundle: bundle, locale: locale)) }
        return names.isEmpty ? Copy.identitiesNoRole(bundle: bundle, locale: locale) : names.joined(separator: ", ")
    }

    /// The line under the summary's title: what stops Finish, else the first thing Fleet still lacks to start, else that Fleet stays stopped.
    public func summaryLead(_ facts: FleetFacts, bundle: Bundle? = nil, locale: Locale = .current) -> String {
        if facts.accounts.isEmpty { return Copy.fleetSetupSummaryLeadNoProvider(bundle: bundle, locale: locale) }
        if let first = missing(facts).compactMap({ fleetMissingSentence($0, bundle: bundle, locale: locale) }).first { return "\(first)." }
        return Copy.fleetSetupSummaryLead(bundle: bundle, locale: locale)
    }

    /// The rows of the summary: the identity, the providers, the Lead reviewer when there is one, and the repositories.
    public func summary(_ facts: FleetFacts, bundle: Bundle? = nil, locale: Locale = .current) -> [FleetSummaryRow] {
        let identityReady = missing(facts).contains(.identity) == false
        let identityDetail: String
        if identityReady == false {
            identityDetail = Copy.fleetSetupSummaryNeedsLogin(bundle: bundle, locale: locale)
        } else if sameIdentity {
            identityDetail = Copy.fleetSetupSummaryActsAs(identity: facts.name(of: idAuthor), bundle: bundle, locale: locale)
        } else {
            identityDetail = Copy.fleetSetupSummaryActsAsRoles(author: facts.name(of: idAuthor), reviewer: facts.name(of: idReviewer), bundle: bundle, locale: locale)
        }
        let providersReady = facts.accounts.isEmpty == false
        var rows = [
            FleetSummaryRow(title: Copy.fleetSetupSummaryIdentity(bundle: bundle, locale: locale), detail: identityDetail, ready: identityReady),
            FleetSummaryRow(
                title: Copy.fleetSetupSummaryProviders(bundle: bundle, locale: locale),
                detail: providersReady
                    ? Copy.fleetSetupSummaryProvidersDetail(
                        author: facts.title(ofAccount: authorAccount ?? ""), reviewer: facts.title(ofAccount: reviewerAccount ?? ""), bundle: bundle, locale: locale)
                    : Copy.fleetSetupProviderNoneTitle(bundle: bundle, locale: locale),
                ready: providersReady),
        ]
        if lead, providersReady {
            let provider = facts.title(ofAccount: leadAccount ?? "")
            rows.append(
                FleetSummaryRow(
                    title: Copy.fleetSetupLeadTitle(bundle: bundle, locale: locale),
                    detail: mode == .bots
                        ? Copy.fleetSetupSummaryLeadDetailAs(provider: provider, identity: facts.name(of: idLead), bundle: bundle, locale: locale)
                        : Copy.fleetSetupSummaryLeadDetail(provider: provider, bundle: bundle, locale: locale),
                    ready: true))
        }
        rows.append(
            FleetSummaryRow(
                title: Copy.fleetSetupSummaryRepos(bundle: bundle, locale: locale),
                detail: repos.isEmpty
                    ? Copy.fleetSetupReposNone(bundle: bundle, locale: locale) : Copy.fleetSetupSummaryReposDetail(count: repos.count, bundle: bundle, locale: locale),
                ready: repos.isEmpty == false))
        return rows
    }
}

extension FleetStep {
    /// Whether Continue is offered on this step: a role cannot be set up with no account signed in, so the providers step waits for one.
    public func canContinue(_ facts: FleetFacts) -> Bool { self == .providers ? facts.accounts.isEmpty == false : true }
}

/// The sentence for something Fleet lacks to start: nil for a program, which the readiness banner names.
public func fleetMissingSentence(_ missing: FleetMissing, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    switch missing {
    case .identity: Copy.fleetStoppedNoIdentity(bundle: bundle, locale: locale)
    case .repos: Copy.fleetStoppedNoRepos(bundle: bundle, locale: locale)
    case .tool: nil
    }
}

/// The page of Settings that fixes it; nil for a program, which the Server page's readiness banner covers.
public func fleetMissingPage(_ missing: FleetMissing) -> SettingsPage? {
    switch missing {
    case .identity: .identities
    case .repos: .watching
    case .tool: nil
    }
}

/// The word of something Fleet lacks to start, for the list in Start Fleet's title.
public func fleetMissingWord(_ missing: FleetMissing, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    switch missing {
    case .identity: Copy.fleetMissingIdentity(bundle: bundle, locale: locale)
    case .repos: Copy.fleetMissingRepos(bundle: bundle, locale: locale)
    case .tool(let name): name
    }
}

/// What Finish's outcome says, in a notice: orange for a choice to change, red for a failure.
public struct FleetNotice: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let failed: Bool
}

/// The notice for an outcome; nil for a file that was made, which the page says by taking the wizard's place.
public func fleetNotice(_ outcome: FleetCreateOutcome, bundle: Bundle? = nil, locale: Locale = .current) -> FleetNotice? {
    func notice(_ title: String, _ detail: String, failed: Bool = false) -> FleetNotice { FleetNotice(title: title, detail: detail, failed: failed) }
    let title = Copy.fleetCreateTitle(bundle: bundle, locale: locale)
    switch outcome {
    case .created: return nil
    case .alreadySetUp: return notice(Copy.fleetCreateAlreadyTitle(bundle: bundle, locale: locale), Copy.fleetCreateAlreadyDetail(bundle: bundle, locale: locale))
    case .refused(_, _, let refusal): return notice(title, Copy.fleetCreateRefusedDetail(reason: refusal.shown(bundle: bundle, locale: locale), bundle: bundle, locale: locale))
    case .hostOlder:
        let older = sessionsHostRestartNotice(bundle: bundle, locale: locale)
        return notice(older.title, older.line)
    case .failed(let refusal): return notice(title, refusal.shown(bundle: bundle, locale: locale), failed: true)
    }
}

/// The line under "Fleet can't read its settings": the reason the host gave for the file, else that the last good settings stay.
public func fleetInvalidDetail(_ config: ServerRead<EngineConfigRead>, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    config.note(bundle: bundle, locale: locale).map { Copy.fleetInvalidDetail(reason: $0, bundle: bundle, locale: locale) } ?? Copy.fleetInvalidDetailNoReason(bundle: bundle, locale: locale)
}

/// The Start Fleet item: it can be pressed only while the engine is stopped and nothing is in its way; otherwise the title says what is missing, that Fleet is not set up, or that it is starting.
public func fleetStartMenuState(connection: ConnectionState, fleet: FleetState, starting: Bool, bundle: Bundle? = nil, locale: Locale = .current) -> (title: String, enabled: Bool) {
    if starting { return (Copy.lifecycleStartStarting(bundle: bundle, locale: locale), false) }
    let start = Copy.lifecycleStart(bundle: bundle, locale: locale)
    guard connection == .stopped else { return (start, false) }
    switch fleet {
    case .stoppedReady: return (start, true)
    case .notSet: return (Copy.lifecycleStartNotConfigured(bundle: bundle, locale: locale), false)
    case .invalid: return (Copy.lifecycleStartInvalid(bundle: bundle, locale: locale), false)
    case .stoppedMissing(let missing):
        return (Copy.lifecycleStartMissing(missing: missing.map { fleetMissingWord($0, bundle: bundle, locale: locale) }.joined(separator: ", "), bundle: bundle, locale: locale), false)
    case .running, .attention: return (start, false)
    }
}

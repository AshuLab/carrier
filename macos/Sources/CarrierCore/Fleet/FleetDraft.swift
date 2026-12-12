import Foundation

// The choices of Fleet's setup before they are saved (docs/adr/0088): who each role signs as, which account runs it, whether there is a Lead reviewer and the repositories to watch.
// Pure values: the defaults, what is still missing and the request come from the draft and the facts. The wizard's views only draw this.

/// How Fleet appears on GitHub: under the person's own login, or as bots of Agent Forge, so that a review can approve.
public enum FleetMode: Equatable, Sendable { case me, bots }

/// What is still to do after the setup, for Fleet to start: the file is made all the same.
public enum FleetMissing: Equatable, Sendable {
    /// A role's identity is not there: no `gh` login for the person's own, or a bot that is not in the registry.
    case identity
    case repos
    /// A program the server needs to start (`carrier`, `node`), as `startMissing` names it.
    case tool(String)
}

public struct FleetDraft: Equatable, Sendable {
    public var mode: FleetMode
    public var idAuthor: FleetIdentity
    public var idReviewer: FleetIdentity
    public var idLead: FleetIdentity
    /// The names of the accounts of `providers.json` that run each role; nil while no account is ready.
    public var authorAccount: String?
    public var reviewerAccount: String?
    public var leadAccount: String?
    /// Whether there is a Lead reviewer, who reviews last.
    public var lead: Bool
    public var repos: [String]

    public init(
        mode: FleetMode = .me, idAuthor: FleetIdentity = .gh, idReviewer: FleetIdentity = .gh, idLead: FleetIdentity = .gh, authorAccount: String? = nil, reviewerAccount: String? = nil,
        leadAccount: String? = nil, lead: Bool = false, repos: [String] = []
    ) {
        (self.mode, self.idAuthor, self.idReviewer, self.idLead) = (mode, idAuthor, idReviewer, idLead)
        (self.authorAccount, self.reviewerAccount, self.leadAccount, self.lead, self.repos) = (authorAccount, reviewerAccount, leadAccount, lead, repos)
    }

    /// The mode the setup opens in: Bots when the registry has a bot, else Me (with no bot, Bots would give the same identities).
    public static func openingMode(_ facts: FleetFacts) -> FleetMode { facts.bots.isEmpty ? .me : .bots }

    /// The first of `options` that is not `other`, else the first: what `carrier init` offers a role after the one before it, so that two roles differ when they can.
    private static func first<Value: Equatable>(of options: [Value], not other: Value?) -> Value? { options.first { $0 != other } ?? options.first }

    /// The identities each mode starts on. Me: every role signs as the person. Bots: the options are the registry's bots and then the person's own login; the Author takes the first, the Reviewer the first that is not the Author's, and the
    /// Lead reviewer the first that is not the Reviewer's. The login never changes a default (`fleet-defaults.json`, shared with the host's tests).
    static func identities(_ mode: FleetMode, _ facts: FleetFacts) -> (author: FleetIdentity, reviewer: FleetIdentity, lead: FleetIdentity) {
        guard mode == .bots else { return (.gh, .gh, .gh) }
        let options = facts.identities
        let author = first(of: options, not: nil) ?? .gh
        let reviewer = first(of: options, not: author) ?? .gh
        return (author, reviewer, first(of: options, not: reviewer) ?? .gh)
    }

    /// The accounts each role starts on by the same rule; with one account, every role has it.
    static func accounts(_ accounts: [FleetAccount]) -> (author: String?, reviewer: String?, lead: String?) {
        let names = accounts.map(\.name)
        let author = first(of: names, not: nil)
        let reviewer = first(of: names, not: author)
        return (author, reviewer, first(of: names, not: reviewer))
    }

    /// The draft the setup opens with, or the one a change of `mode` starts again from; no repositories are chosen.
    public static func defaults(_ facts: FleetFacts, mode: FleetMode? = nil) -> FleetDraft {
        let mode = mode ?? openingMode(facts)
        let ids = identities(mode, facts), accounts = accounts(facts.accounts)
        return FleetDraft(
            mode: mode, idAuthor: ids.author, idReviewer: ids.reviewer, idLead: ids.lead, authorAccount: accounts.author, reviewerAccount: accounts.reviewer, leadAccount: accounts.lead
        )
    }

    /// Changes the mode: the identities start again for it, and the accounts, the Lead reviewer and the repositories stay.
    public mutating func choose(_ mode: FleetMode, _ facts: FleetFacts) {
        let ids = Self.identities(mode, facts)
        (self.mode, idAuthor, idReviewer, idLead) = (mode, ids.author, ids.reviewer, ids.lead)
    }

    /// The draft after the facts changed (the person signed in to an account, created a bot, a project came): what is still possible stays as chosen, and the rest starts from the defaults.
    public func reconciled(with facts: FleetFacts) -> FleetDraft {
        let start = Self.defaults(facts, mode: mode)
        let names = Set(facts.accounts.map(\.name))
        func identity(_ own: FleetIdentity, _ fallback: FleetIdentity) -> FleetIdentity { own == .gh || facts.offers(own) ? own : fallback }
        func account(_ own: String?, _ fallback: String?) -> String? { own.flatMap { names.contains($0) ? $0 : nil } ?? fallback }
        var kept = self
        kept.idAuthor = identity(idAuthor, start.idAuthor)
        kept.idReviewer = identity(idReviewer, start.idReviewer)
        kept.idLead = identity(idLead, start.idLead)
        kept.authorAccount = account(authorAccount, start.authorAccount)
        kept.reviewerAccount = account(reviewerAccount, start.reviewerAccount)
        kept.leadAccount = account(leadAccount, start.leadAccount)
        kept.repos = repos.filter(facts.repos.contains)
        return kept
    }

    /// Both roles sign as one account, so the Reviewer can only comment (GitHub does not let an account approve its own pull request).
    public var sameIdentity: Bool { idAuthor == idReviewer }

    /// The Lead reviewer is on and signs as the Author's account, so it cannot approve either.
    public var leadSignsAsAuthor: Bool { lead && idLead == idAuthor }

    /// The identities of the roles that are on.
    private var identitiesInUse: [FleetIdentity] { [idAuthor, idReviewer] + (lead ? [idLead] : []) }

    /// What is still to do for Fleet to start: shown in the summary, and what the file made with this draft will say. Not what stops Finish (`canFinish`).
    public func missing(_ facts: FleetFacts) -> [FleetMissing] {
        var found: [FleetMissing] = []
        if identitiesInUse.allSatisfy(facts.offers) == false { found.append(.identity) }
        if repos.isEmpty { found.append(.repos) }
        return found
    }

    /// Every role that is on has an account that is ready, and the repositories are as many as the host takes: with no account ready the file would not be made.
    public func canFinish(_ facts: FleetFacts) -> Bool {
        let ready = Set(facts.accounts.map(\.name))
        let accounts = [authorAccount, reviewerAccount] + (lead ? [leadAccount] : [])
        return accounts.allSatisfy { $0.map(ready.contains) ?? false } && repos.count <= CreateEngineConfig.maximumRepos
    }

    /// The request that makes the file; nil while `canFinish` is false.
    public func request(_ facts: FleetFacts) -> CreateEngineConfig? {
        guard canFinish(facts), let author = authorAccount, let reviewer = reviewerAccount else { return nil }
        let leadRole = lead ? leadAccount.map { CreateEngineConfig.Role(identity: idLead, provider: $0) } : nil
        return CreateEngineConfig(
            author: CreateEngineConfig.Role(identity: idAuthor, provider: author), reviewer: CreateEngineConfig.Role(identity: idReviewer, provider: reviewer), leadReviewer: leadRole, repos: repos
        )
    }
}

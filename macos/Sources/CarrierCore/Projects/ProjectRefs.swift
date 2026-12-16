import Foundation

// The worktrees and branches of a project's page (docs/macos/projects.md): what the host's `listProjectRefs`, `checkProjectRefs`, `findFinishedRefs` and `removeProjectRefs`
// say and take, and the words of its rows and questions.

public enum RefCategory: String, Codable, CaseIterable, Sendable {
    case sessions, epics, other

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .sessions: Copy.projectsRefsSessions(bundle: bundle, locale: locale)
        case .epics: Copy.projectsRefsEpics(bundle: bundle, locale: locale)
        case .other: Copy.projectsRefsOther(bundle: bundle, locale: locale)
        }
    }

    public func about(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .sessions: Copy.projectsRefsSessionsAbout(bundle: bundle, locale: locale)
        case .epics: Copy.projectsRefsEpicsAbout(bundle: bundle, locale: locale)
        case .other: Copy.projectsRefsOtherAbout(bundle: bundle, locale: locale)
        }
    }
}

/// The one word of a row's chip. The host decides it: the app never calls anything safe on its own.
public enum WorktreeVerdict: String, Decodable, Equatable, Sendable, CaseIterable {
    case inUse, unsaved, inReview, safe, prClosed, pushed, unchecked

    /// How loud its chip is: the accent for what is going on, orange for what would be lost, green for what is done and grey for the rest.
    public enum Tone: Equatable, Sendable { case accent, warning, success, neutral }

    public var tone: Tone {
        switch self {
        case .inUse, .inReview: .accent
        case .unsaved: .warning
        case .safe: .success
        case .pushed, .prClosed, .unchecked: .neutral
        }
    }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .inUse: Copy.projectsWorktreeVerdictInUse(bundle: bundle, locale: locale)
        case .unsaved: Copy.projectsWorktreeVerdictUnsavedWork(bundle: bundle, locale: locale)
        case .inReview: Copy.projectsWorktreeVerdictInReview(bundle: bundle, locale: locale)
        case .safe: Copy.projectsWorktreeVerdictSafeToRemove(bundle: bundle, locale: locale)
        case .pushed: Copy.projectsWorktreeVerdictPushed(bundle: bundle, locale: locale)
        case .prClosed: Copy.projectsWorktreeVerdictPrClosed(bundle: bundle, locale: locale)
        case .unchecked: Copy.projectsRefsNotChecked(bundle: bundle, locale: locale)
        }
    }
}

/// One thing of a project's repository that can be removed, as the host lists it, and what removing it would lose once it was checked.
public struct ProjectRef: Decodable, Equatable, Identifiable, Sendable {
    public enum Place: String, Decodable, Sendable { case main, worktree, branch, origin }

    public struct Session: Decodable, Equatable, Sendable {
        public let id: String
        public let title: String?

        public init(id: String, title: String? = nil) { (self.id, self.title) = (id, title) }
    }

    public struct PullRequest: Decodable, Equatable, Sendable {
        public enum State: String, Decodable, Sendable { case open, draft, merged, closed }

        public let number: Int
        public let url: String
        public let state: State

        public init(number: Int, url: String, state: State) { (self.number, self.url, self.state) = (number, url, state) }
    }

    /// What `checkProjectRefs` adds: absent on a listed one.
    public struct Check: Equatable, Sendable {
        public var verdict: WorktreeVerdict
        public var dirty: Int
        public var hidden: Bool
        public var onlyHere: Int
        public var env: [String]
        public var unread: Bool
        public var pullRequest: PullRequest?

        public init(verdict: WorktreeVerdict, dirty: Int = 0, hidden: Bool = false, onlyHere: Int = 0, env: [String] = [], unread: Bool = false, pullRequest: PullRequest? = nil) {
            (self.verdict, self.dirty, self.hidden, self.onlyHere, self.env, self.unread, self.pullRequest) = (verdict, dirty, hidden, onlyHere, env, unread, pullRequest)
        }
    }

    public let id: String
    public let place: Place
    public let category: RefCategory
    public let feature: String?
    public let path: String?
    /// Nil when HEAD is detached.
    public let branch: String?
    public let sha: String
    /// The commit of `origin/<branch>`, nil when origin has no such branch.
    public let origin: String?
    public let isDefault: Bool
    public let session: Session?
    public let sessionBranch: Bool
    public let open: Bool
    public let locked: Bool
    /// Milliseconds since the epoch.
    public let at: Double
    public var check: Check?

    public init(
        id: String, place: Place, category: RefCategory = .other, feature: String? = nil, path: String? = nil, branch: String?, sha: String = "", origin: String? = nil, isDefault: Bool = false,
        session: Session? = nil, sessionBranch: Bool = false, open: Bool = false, locked: Bool = false, at: Double = 0, check: Check? = nil
    ) {
        (self.id, self.place, self.category, self.feature, self.path, self.branch, self.sha, self.origin) = (id, place, category, feature, path, branch, sha, origin)
        (self.isDefault, self.session, self.sessionBranch, self.open, self.locked, self.at, self.check) = (isDefault, session, sessionBranch, open, locked, at, check)
    }

    private enum CodingKeys: String, CodingKey {
        case id, category, feature, path, branch, sha, origin, isDefault, session, sessionBranch, open, locked, at, verdict, dirty, hidden, onlyHere, env, unread, pullRequest
        case place = "where"
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        place = try values.decode(Place.self, forKey: .place)
        category = try values.decode(RefCategory.self, forKey: .category)
        feature = try values.decodeIfPresent(String.self, forKey: .feature)
        path = try values.decodeIfPresent(String.self, forKey: .path)
        branch = try values.decodeIfPresent(String.self, forKey: .branch)
        sha = try values.decode(String.self, forKey: .sha)
        origin = try values.decodeIfPresent(String.self, forKey: .origin)
        isDefault = try values.decode(Bool.self, forKey: .isDefault)
        session = try values.decodeIfPresent(Session.self, forKey: .session)
        sessionBranch = try values.decodeIfPresent(Bool.self, forKey: .sessionBranch) ?? false
        open = try values.decode(Bool.self, forKey: .open)
        locked = try values.decode(Bool.self, forKey: .locked)
        at = try values.decode(Double.self, forKey: .at)
        // a verdict this app has no name for reads as not checked, never as safe
        if let word = try values.decodeIfPresent(String.self, forKey: .verdict) {
            check = Check(
                verdict: WorktreeVerdict(rawValue: word) ?? .unchecked,
                dirty: try values.decodeIfPresent(Int.self, forKey: .dirty) ?? 0,
                hidden: try values.decodeIfPresent(Bool.self, forKey: .hidden) ?? false,
                onlyHere: try values.decodeIfPresent(Int.self, forKey: .onlyHere) ?? 0,
                env: try values.decodeIfPresent([String].self, forKey: .env) ?? [],
                unread: try values.decodeIfPresent(Bool.self, forKey: .unread) ?? false,
                pullRequest: try values.decodeIfPresent(PullRequest.self, forKey: .pullRequest))
        }
    }

    /// Whether several-at-once may take it: what a single removal treats with care is removed on its own.
    public var canPick: Bool { locked == false && open == false && isDefault == false && (place == .worktree || place == .branch) }

    /// Why it cannot be picked, for the box's tooltip.
    public func pickRefusal(bundle: Bundle? = nil, locale: Locale = .current) -> String? {
        if locked { return Copy.projectsRefsEpicRunning(bundle: bundle, locale: locale) }
        if open { return Copy.projectsRefsOpenAlone(bundle: bundle, locale: locale) }
        if isDefault { return Copy.projectsRefsDefaultAlone(bundle: bundle, locale: locale) }
        return place == .origin ? Copy.projectsRefsOriginAlone(bundle: bundle, locale: locale) : nil
    }

    /// Whether the trash can ask to remove it: the main clone only loses a branch that is not the default one, and nothing of a running epic goes.
    public var canRemove: Bool {
        if locked { return false }
        return place != .main || (branch != nil && isDefault == false && open == false)
    }

    /// Whether removing it would lose work: a worktree keeps its branch when picked with others, so only its files count; a branch loses its commits.
    public var loses: Bool {
        guard let check else { return true }
        return check.dirty > 0 || check.hidden || ((place == .branch || place == .origin || branch == nil) && check.onlyHere > 0)
    }

    public func title(bundle: Bundle? = nil, locale: Locale = .current) -> String { branch ?? Copy.projectsWorktreeDetached(bundle: bundle, locale: locale) }

    /// Who it is and how old: the session or the kind of a worktree; nil for a branch with no session.
    private func who(bundle: Bundle?, locale: Locale) -> String? {
        if place == .main { return Copy.projectsWorktreeMainClone(bundle: bundle, locale: locale) }
        if let session { return session.title ?? Copy.projectsWorktreeUntitled(bundle: bundle, locale: locale) }
        guard place == .worktree else { return nil }
        switch category {
        case .sessions: return Copy.projectsWorktreeNoSession(bundle: bundle, locale: locale)
        case .epics: return branch == nil ? Copy.projectsWorktreeKindReviewer(bundle: bundle, locale: locale) : Copy.projectsWorktreeKindEpic(bundle: bundle, locale: locale)
        case .other: return Copy.projectsWorktreeKindOwn(bundle: bundle, locale: locale)
        }
    }

    /// Where its work stands, joined by " · ". Before the check only what the listing knows.
    private func facts(bundle: Bundle?, locale: Locale) -> [String] {
        var found: [String] = []
        if isDefault, place != .main { found.append(Copy.projectsRefsDefaultBranch(bundle: bundle, locale: locale)) }
        if place == .origin { found.append(Copy.projectsRefsOnlyOrigin(bundle: bundle, locale: locale)) }
        if place == .branch, origin != nil, isDefault == false { found.append(Copy.projectsRefsBothPlaces(bundle: bundle, locale: locale)) }
        if open { found.append(Copy.projectsWorktreeStateOpen(bundle: bundle, locale: locale)) }
        if locked { found.append(Copy.projectsRefsRunning(bundle: bundle, locale: locale)) }
        guard let check else { return found }
        if check.unread { return found + [Copy.projectsRefsUnreadable(bundle: bundle, locale: locale)] }
        if check.dirty > 0 { found.append(Copy.projectsRefsDirty(count: check.dirty, bundle: bundle, locale: locale)) }
        if check.onlyHere > 0, check.pullRequest?.state != .merged { found.append(Copy.projectsRefsOnlyHere(count: check.onlyHere, bundle: bundle, locale: locale)) }
        switch check.pullRequest?.state {
        case .merged: found.append(Copy.projectsWorktreeStateMerged(bundle: bundle, locale: locale))
        case .open, .draft: found.append(Copy.projectsWorktreeStatePrOpen(bundle: bundle, locale: locale))
        case .closed: found.append(Copy.projectsWorktreeStatePrClosed(bundle: bundle, locale: locale))
        case nil:
            if check.verdict == .safe, isDefault == false { found.append(Copy.projectsWorktreeStateInMain(bundle: bundle, locale: locale)) }
            if check.verdict == .pushed { found.append(Copy.projectsWorktreeStatePushed(bundle: bundle, locale: locale)) }
        }
        return found
    }

    /// The row's two lines under its name, one of them blank when there is nothing to say: the row is as tall before its check as after. The second is the one a removal's progress replaces.
    public func lines(now: Date, format: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current) -> [String] {
        let age = place == .main || at <= 0 ? nil : timeText(Date(timeIntervalSince1970: at / 1000), now: now, format: format, bundle: bundle)
        let first = [who(bundle: bundle, locale: locale), age].compactMap { $0 }.joined(separator: " · ")
        let second = facts(bundle: bundle, locale: locale).joined(separator: " · ")
        return [first, second].map { $0.isEmpty ? " " : $0 }
    }
}

/// The reply of `listProjectRefs`.
public struct ProjectRefsReply: Decodable, Equatable, Sendable {
    public struct Count: Decodable, Equatable, Sendable {
        /// The folders of the category's worktrees.
        public let worktrees: [String]
        public let branches: Int

        public init(worktrees: [String] = [], branches: Int = 0) { (self.worktrees, self.branches) = (worktrees, branches) }
    }

    public let defaultBranch: String?
    public let main: ProjectRef
    private let counts: [String: Count]
    private let matches: [String: Int]
    public let refs: [ProjectRef]
    public let total: Int
    public let pickable: [String]

    public init(defaultBranch: String?, main: ProjectRef, counts: [RefCategory: Count] = [:], matches: [RefCategory: Int] = [:], refs: [ProjectRef], total: Int? = nil, pickable: [String] = []) {
        (self.defaultBranch, self.main, self.refs, self.pickable) = (defaultBranch, main, refs, pickable)
        self.total = total ?? refs.count
        self.counts = Dictionary(uniqueKeysWithValues: counts.map { ($0.key.rawValue, $0.value) })
        self.matches = Dictionary(uniqueKeysWithValues: matches.map { ($0.key.rawValue, $0.value) })
    }

    public func count(_ category: RefCategory) -> Count { counts[category.rawValue] ?? Count() }
    public func matching(_ category: RefCategory) -> Int { matches[category.rawValue] ?? 0 }
}

struct ProjectRefsChecked: Decodable, Sendable { let refs: [ProjectRef] }

/// One removal as the person accepted it.
public struct RefRemoval: Encodable, Equatable, Sendable {
    public var id: String
    public var sha: String
    public var dirty: Int?
    public var hidden: Bool?
    public var branch: Bool?
    public var origin: String?
    public var stop: Bool?
    public var safeOnly: Bool?

    public init(id: String, sha: String, dirty: Int? = nil, hidden: Bool? = nil, branch: Bool? = nil, origin: String? = nil, stop: Bool? = nil, safeOnly: Bool? = nil) {
        (self.id, self.sha, self.dirty, self.hidden, self.branch, self.origin, self.stop, self.safeOnly) = (id, sha, dirty, hidden, branch, origin, stop, safeOnly)
    }
}

/// What `removeProjectRefs` says of each one asked: nil error when it went.
public struct RefRemoved: Decodable, Equatable, Sendable {
    public struct Failure: Decodable, Equatable, Sendable {
        let code: String?
        let text: String
        let params: [String: TextParam]?

        public init(code: String?, text: String, params: [String: TextParam]? = nil) { (self.code, self.text, self.params) = (code, text, params) }

        public func shown(bundle: Bundle? = nil, locale: Locale = .current) -> String { shownText(text, code: code, params: params, bundle: bundle, locale: locale) }
    }

    public let id: String
    public let error: Failure?

    public init(id: String, error: Failure? = nil) { (self.id, self.error) = (id, error) }
}

struct ProjectRefsRemoved: Decodable, Sendable { let results: [RefRemoved] }

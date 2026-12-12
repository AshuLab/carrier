import Foundation

// The worktrees group of a project's page (docs/specs/projects.md, Scope 13, docs/specs/worktree-state-in-projects.md): the host's `listProjectWorktrees` answer and the words of its rows.

/// A worktree of a project as the host lists it: any that git reports for the project's clone and that is still on disk, with its kind and the session whose worktree it is.
public struct ProjectWorktree: Decodable, Equatable, Identifiable, Sendable {
    /// Whose it is, by where it lives and by its session: a session's, an epic's or a reviewer's (the engine's, removed by the engine when the epic ends), or one the person made.
    public enum Kind: String, Decodable, Sendable { case session, epic, reviewer, own }

    /// What is happening to it now: a session of it is open (first), or it holds uncommitted changes.
    public enum Activity: String, Decodable, Sendable { case sessionOpen, uncommitted }

    /// Where its work stands, the first that applies: its session's pull request is merged, its HEAD is in the remote default branch, it has commits no other branch holds,
    /// its pull request is open or draft, closed, else pushed.
    public enum Integration: String, Decodable, Sendable { case merged, inMain, notPushed, prOpen, prClosed, pushed }

    /// The pull request saved on its session.
    public struct PullRequest: Decodable, Equatable, Sendable {
        public let number: Int
        public let url: String

        public init(number: Int, url: String) {
            self.number = number
            self.url = url
        }
    }

    public struct Session: Decodable, Equatable, Sendable {
        public let id: String
        public let title: String?

        public init(id: String, title: String? = nil) {
            self.id = id
            self.title = title
        }
    }

    public let path: String
    public let kind: Kind
    /// Nil when HEAD is detached.
    public let branch: String?
    /// Nil for a worktree whose session is gone.
    public let session: Session?
    /// Milliseconds since the epoch: the session's last activity, or the folder's modification time with no session.
    public let lastActiveAt: Double
    /// Nil when nothing is happening to it.
    public let activity: Activity?
    public let integration: Integration
    /// The session's saved pull request, whatever the integration; nil with no session or none linked.
    public let pullRequest: PullRequest?

    public var id: String { path }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        path = try values.decode(String.self, forKey: .path)
        kind = try values.decode(Kind.self, forKey: .kind)
        branch = try values.decodeIfPresent(String.self, forKey: .branch)
        session = try values.decodeIfPresent(Session.self, forKey: .session)
        lastActiveAt = try values.decode(Double.self, forKey: .lastActiveAt)
        activity = try values.decodeIfPresent(Activity.self, forKey: .activity)
        integration = try values.decode(Integration.self, forKey: .integration)
        pullRequest = try values.decodeIfPresent(PullRequest.self, forKey: .pullRequest)
    }

    private enum CodingKeys: String, CodingKey { case path, kind, branch, session, lastActiveAt, activity, integration, pullRequest }

    public init(path: String, kind: Kind = .session, branch: String?, session: Session?, lastActiveAt: Double, activity: Activity? = nil, integration: Integration, pullRequest: PullRequest? = nil) {
        self.path = path
        self.kind = kind
        self.branch = branch
        self.session = session
        self.lastActiveAt = lastActiveAt
        self.activity = activity
        self.integration = integration
        self.pullRequest = pullRequest
    }
}

/// What `listProjectWorktrees` answers for a folder: the project's own folder with its branch, then its worktrees.
public struct ProjectWorktrees: Decodable, Equatable, Sendable {
    public struct Main: Decodable, Equatable, Sendable {
        /// What the project's own folder would lose in the Trash.
        public enum State: String, Decodable, Sendable { case uncommitted, notPushed, clean }

        public let path: String
        public let branch: String?
        /// What the project's own folder would lose in the Trash or by being deleted: `uncommitted`, `notPushed` (commits no remote holds) or `clean`.
        public let state: State

        public init(path: String, branch: String?, state: State = .clean) {
            self.path = path
            self.branch = branch
            self.state = state
        }
    }

    public let main: Main
    public let worktrees: [ProjectWorktree]

    public init(main: Main, worktrees: [ProjectWorktree]) {
        self.main = main
        self.worktrees = worktrees
    }
}

extension Array where Element == ProjectWorktree {
    /// Whether one of the person's worktrees (a session's, or one they made) holds work that is not pushed, which is what a project's row in the sheet says in orange;
    /// an epic's or a reviewer's is the engine's, which removes it when the epic ends, and never asks the person for anything.
    public var hasUnpushedWork: Bool { contains { ($0.kind == .session || $0.kind == .own) && $0.integration == .notPushed } }

    /// Whether one has a session and is Merged or In main, the only ones Clean up can take, so the only case where the page asks the host what it takes (that walks the folders).
    public var hasFinished: Bool { contains { $0.kind == .session && $0.session != nil && ($0.integration == .merged || $0.integration == .inMain) } }
}

/// One row of the Worktrees and disk group, in words.
public struct WorktreeRow: Equatable, Identifiable, Sendable {
    public let id: String
    /// The branch, "Detached HEAD" when it has none.
    public let branch: String
    /// Whose it is; nil for the main clone.
    public let kind: ProjectWorktree.Kind?
    /// The session that made it ("No session" when it is gone); nil for the main clone and for a worktree that is not a session's.
    public let session: String?
    /// How long since it was last used ("3d"); nil for the main clone.
    public let age: String?
    /// What is happening to the worktree; nil when nothing is, and for the main clone.
    public let activityKind: ProjectWorktree.Activity?
    /// Where its work stands; nil for the main clone.
    public let integrationKind: ProjectWorktree.Integration?
    /// The one word of the worktree's chip, from its activity and its integration; nil for the main clone.
    public let verdict: WorktreeVerdict?
    /// The facts under the verdict, the activity and the integration in words joined by " · " ("Uncommitted changes · In main"); nil for the main clone.
    public let facts: String?
    /// The session's saved pull request, whose number opens its page; nil for the main clone and a worktree with none.
    public let pullRequest: ProjectWorktree.PullRequest?
    /// What the folder takes on disk, as the host last measured it; nil when it has not (a worktree made since).
    public var bytes: Int?

    /// The size as the row says it: a dash until it is measured.
    public var size: String { bytes.map(formatDiskSize) ?? "—" }

    /// Whether the row has a Remove button: a session's worktree does; the main clone, an epic's, a reviewer's and the person's own do not.
    public var hasRemove: Bool { kind == .session }
    /// Whether the engine makes this worktree and removes it when the epic ends, which its row says.
    public var isEngines: Bool { kind == .epic || kind == .reviewer }
    /// Why its Remove button is disabled: only while its session is open. An uncommitted change is refused by the host, with its words, when the button is pressed.
    public func removeBlockedBy(bundle: Bundle? = nil, locale: Locale = .current) -> String? { activityKind == .sessionOpen ? worktreeOpenWords(bundle: bundle, locale: locale) : nil }

    /// The row's second line: the session (or the kind, for one that is not a session's) and the age, "Main clone" for the main one; an epic's or a reviewer's adds a line that says the engine removes it.
    public func detail(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        guard let kind else { return Copy.projectsWorktreeMainClone(bundle: bundle, locale: locale) }
        let who: String
        switch kind {
        case .session: who = session ?? Copy.projectsWorktreeNoSession(bundle: bundle, locale: locale)
        case .epic: who = Copy.projectsWorktreeKindEpic(bundle: bundle, locale: locale)
        case .reviewer: who = Copy.projectsWorktreeKindReviewer(bundle: bundle, locale: locale)
        case .own: who = Copy.projectsWorktreeKindOwn(bundle: bundle, locale: locale)
        }
        let line = [who, age].compactMap { $0 }.joined(separator: " · ")
        return isEngines ? line + "\n" + Copy.projectsWorktreeEngineRemoves(bundle: bundle, locale: locale) : line
    }
}

private func branchWords(_ branch: String?, bundle: Bundle?, locale: Locale) -> String { branch ?? Copy.projectsWorktreeDetached(bundle: bundle, locale: locale) }

/// The main clone first, then each worktree as the host listed it; `sizes` are the host's figures by folder.
public func worktreeRows(
    _ reply: ProjectWorktrees, sizes: [String: Int] = [:], now: Date, format: TimeFormat = .stored(), bundle: Bundle? = nil, locale: Locale = .current
) -> [WorktreeRow] {
    let main = WorktreeRow(id: reply.main.path, branch: branchWords(reply.main.branch, bundle: bundle, locale: locale), kind: nil, session: nil, age: nil, activityKind: nil, integrationKind: nil, verdict: nil, facts: nil, pullRequest: nil, bytes: sizes[reply.main.path])
    return [main] + reply.worktrees.map { worktree in
        WorktreeRow(
            id: worktree.path,
            branch: branchWords(worktree.branch, bundle: bundle, locale: locale),
            kind: worktree.kind,
            session: worktree.kind == .session ? worktree.session.map { $0.title ?? Copy.projectsWorktreeUntitled(bundle: bundle, locale: locale) } ?? Copy.projectsWorktreeNoSession(bundle: bundle, locale: locale) : nil,
            age: timeText(Date(timeIntervalSince1970: worktree.lastActiveAt / 1000), now: now, format: format, bundle: bundle),
            activityKind: worktree.activity,
            integrationKind: worktree.integration,
            verdict: WorktreeVerdict(activity: worktree.activity, integration: worktree.integration),
            facts: [worktree.activity.map { activityWords($0, bundle: bundle, locale: locale) }, integrationWords(worktree.integration, bundle: bundle, locale: locale)].compactMap { $0 }.joined(separator: " · "),
            pullRequest: worktree.pullRequest,
            bytes: sizes[worktree.path]
        )
    }
}

private func activityWords(_ activity: ProjectWorktree.Activity, bundle: Bundle?, locale: Locale) -> String {
    switch activity {
    case .sessionOpen: Copy.projectsWorktreeStateOpen(bundle: bundle, locale: locale)
    case .uncommitted: Copy.projectsWorktreeStateUncommitted(bundle: bundle, locale: locale)
    }
}

private func integrationWords(_ integration: ProjectWorktree.Integration, bundle: Bundle?, locale: Locale) -> String {
    switch integration {
    case .merged: Copy.projectsWorktreeStateMerged(bundle: bundle, locale: locale)
    case .inMain: Copy.projectsWorktreeStateInMain(bundle: bundle, locale: locale)
    case .notPushed: Copy.projectsWorktreeStateNotPushed(bundle: bundle, locale: locale)
    case .prOpen: Copy.projectsWorktreeStatePrOpen(bundle: bundle, locale: locale)
    case .prClosed: Copy.projectsWorktreeStatePrClosed(bundle: bundle, locale: locale)
    case .pushed: Copy.projectsWorktreeStatePushed(bundle: bundle, locale: locale)
    }
}

/// What a worktree is to the person in one word, from what is happening to it and where its work stands, the first that applies: a session of it is open (in use); it holds uncommitted changes or commits no other branch holds
/// (unsaved work); its pull request is open (in review); it is merged or in main (safe to remove); its pull request was closed; else it is pushed.
public enum WorktreeVerdict: Equatable, Sendable, CaseIterable {
    case inUse, unsavedWork, inReview, safeToRemove, pushed, prClosed

    /// How loud its chip is: the accent for what is going on, orange for what would be lost, green for what is done and grey for the rest.
    public enum Tone: Equatable, Sendable { case accent, warning, success, neutral }

    public init(activity: ProjectWorktree.Activity?, integration: ProjectWorktree.Integration) {
        if activity == .sessionOpen {
            self = .inUse
        } else if activity == .uncommitted || integration == .notPushed {
            self = .unsavedWork
        } else {
            switch integration {
            case .prOpen: self = .inReview
            case .merged, .inMain: self = .safeToRemove
            case .prClosed: self = .prClosed
            case .pushed, .notPushed: self = .pushed
            }
        }
    }

    public var tone: Tone {
        switch self {
        case .inUse, .inReview: .accent
        case .unsavedWork: .warning
        case .safeToRemove: .success
        case .pushed, .prClosed: .neutral
        }
    }

    public func words(bundle: Bundle? = nil, locale: Locale = .current) -> String {
        switch self {
        case .inUse: Copy.projectsWorktreeVerdictInUse(bundle: bundle, locale: locale)
        case .unsavedWork: Copy.projectsWorktreeVerdictUnsavedWork(bundle: bundle, locale: locale)
        case .inReview: Copy.projectsWorktreeVerdictInReview(bundle: bundle, locale: locale)
        case .safeToRemove: Copy.projectsWorktreeVerdictSafeToRemove(bundle: bundle, locale: locale)
        case .pushed: Copy.projectsWorktreeVerdictPushed(bundle: bundle, locale: locale)
        case .prClosed: Copy.projectsWorktreeVerdictPrClosed(bundle: bundle, locale: locale)
        }
    }
}

/// What the host says when a session holds the worktree, which is also why the button is off while it is.
public func worktreeOpenWords(bundle: Bundle? = nil, locale: Locale = .current) -> String { Copy.projectsWorktreeOpen(bundle: bundle, locale: locale) }

/// The reply of `previewProjectCleanup` and `cleanProjectWorktrees`: the finished worktrees (with a session, Merged or In main) nothing blocks (the ones Clean up removes, or removed) with the bytes each folder holds, and the ones it skips with the reason.
public struct ProjectCleanup: Decodable, Equatable, Sendable {
    public struct Removed: Decodable, Equatable, Sendable {
        public let path: String
        public let bytes: Int

        public init(path: String, bytes: Int) {
            self.path = path
            self.bytes = bytes
        }
    }

    public struct Skipped: Decodable, Equatable, Sendable {
        public let path: String
        public let reason: String
        /// The text code and parameters of `reason`.
        public let code: String
        public let params: [String: TextParam]

        public init(path: String, reason: String, code: String, params: [String: TextParam] = [:]) {
            self.path = path
            self.reason = reason
            self.code = code
            self.params = params
        }

        /// The reason in the person's language: the copy of its code, else its words.
        public func shownReason(bundle: Bundle? = nil, locale: Locale = .current) -> String { shownText(reason, code: code, params: params, bundle: bundle, locale: locale) }
    }

    public let removed: [Removed]
    public let skipped: [Skipped]

    public init(removed: [Removed], skipped: [Skipped]) {
        self.removed = removed
        self.skipped = skipped
    }

    public var bytes: Int { removed.reduce(0) { $0 + $1.bytes } }
}

/// The Clean up button's detail: how many worktrees it takes and how much they hold ("3 worktrees, 1.2 GB"); nil when there is none to take, which hides the button.
public func cleanUpWords(_ cleanup: ProjectCleanup, bundle: Bundle? = nil, locale: Locale = .current) -> String? {
    guard cleanup.removed.isEmpty == false else { return nil }
    return Copy.projectsCleanUpWords(
        count: cleanup.removed.count, size: ByteCountFormatter.string(fromByteCount: Int64(cleanup.bytes), countStyle: .file), bundle: bundle, locale: locale)
}

/// What Clean up reports after it ran: what went and, for each worktree it skipped, its folder's name and the reason.
public func cleanUpReport(_ cleanup: ProjectCleanup, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    var lines: [String] = []
    if let taken = cleanUpWords(cleanup, bundle: bundle, locale: locale) { lines.append(Copy.projectsCleanUpRemoved(taken: taken, bundle: bundle, locale: locale)) }
    for skip in cleanup.skipped {
        lines.append(Copy.projectsCleanUpSkipped(name: (skip.path as NSString).lastPathComponent, reason: skip.shownReason(bundle: bundle, locale: locale), bundle: bundle, locale: locale))
    }
    return lines.isEmpty ? Copy.projectsCleanUpNothing(bundle: bundle, locale: locale) : lines.joined(separator: "\n")
}

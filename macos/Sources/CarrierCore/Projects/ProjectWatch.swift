import Foundation

// The Carrier switch of a project (docs/specs/projects.md, "The watch"): watching a project is its `owner/name` in the `repos` of the engine config of the project's HOST, which the host says
// (`listWatchedRepos`) and changes (`watchProject`, `unwatchProject`), so the switch works on any server and the app never reads an `engine.json` for it. The words are the Watching page's
// (`settingsNote`, `reloadWords`, `reposProblem`, `removalText`), so the two pages cannot disagree about the file.

/// Whether `repo` is in `names`, compared as GitHub does, ignoring case.
public func isWatched(_ repo: String, in names: [String]) -> Bool {
    names.contains { $0.lowercased() == repo.lowercased() }
}

/// What a project's Carrier switch shows and does.
public struct ProjectWatchRow: Equatable, Sendable {
    public var isOn: Bool
    /// False for a project with no GitHub origin and while the host has not said what it watches.
    public var canChange: Bool
    public var detail: String
    /// Orange, in the place of the detail.
    public var problem: String?
}

/// When Carrier uses a watched repo, as the host's engine says: that it applies it to the next epic, that it is stopped and reads the change when it starts, or that it kept its settings or did not answer.
func watchNote(repo: String, engineRunning: Bool, outcome: ReloadOutcome?, bundle: Bundle?, locale: Locale) -> String {
    guard engineRunning else { return Copy.settingsNoteStopped(repo: repo, bundle: bundle, locale: locale) }
    switch outcome {
    case .refused?: return Copy.settingsNoteRefused(bundle: bundle, locale: locale)
    case .noAnswer?: return Copy.settingsNoteNoAnswer(repo: repo, bundle: bundle, locale: locale)
    default: return Copy.settingsNoteApplies(repo: repo, bundle: bundle, locale: locale)
    }
}

/// The switch's row. `repos` is what the host last said it watches (nil when it could not say) and `engineRunning` whether its engine runs; `outcome` is what the engine answered to the
/// last change and `failure` why the last change was refused. A stopped engine says it reads the change when it starts.
public func projectWatchRow(
    repo: String?, repos: [String]?, configMissing: Bool = false, engineRunning: Bool, outcome: ReloadOutcome?, failure: String?, bundle: Bundle? = nil, locale: Locale = .current
) -> ProjectWatchRow {
    guard let repo else {
        return ProjectWatchRow(isOn: false, canChange: false, detail: Copy.projectsWatchNoOrigin(bundle: bundle, locale: locale), problem: nil)
    }
    if configMissing {
        return ProjectWatchRow(isOn: false, canChange: false, detail: Copy.projectsWatchNoConfig(bundle: bundle, locale: locale), problem: nil)
    }
    guard let repos else {
        return ProjectWatchRow(isOn: false, canChange: false, detail: "", problem: Copy.projectsWatchNoEngine(bundle: bundle, locale: locale))
    }
    let isOn = isWatched(repo, in: repos)
    let detail = isOn
        ? watchNote(repo: repo, engineRunning: engineRunning, outcome: outcome, bundle: bundle, locale: locale)
        : engineRunning ? Copy.projectsWatchOff(repo: repo, bundle: bundle, locale: locale) : Copy.projectsWatchOffStopped(repo: repo, bundle: bundle, locale: locale)
    let answer = isOn && outcome?.isProblem == true ? outcome.flatMap { reloadWords($0, bundle: bundle, locale: locale) } : nil
    return ProjectWatchRow(isOn: isOn, canChange: true, detail: detail, problem: failure ?? reposProblem(repos, bundle: bundle, locale: locale) ?? answer)
}

extension ProjectsModel {
    /// Asks the host what its engine watches and whether it runs. A host that does not answer leaves what was known (nothing, at the first ask), and one older than the app says nothing: the row then says it cannot tell.
    public func refreshWatched() async {
        guard let said = try? await host.listWatchedRepos() else { return }
        if watchedRepos != said.repos { watchedRepos = said.repos }
        let missing = said.repos == nil
        if watchConfigMissing != missing { watchConfigMissing = missing }
        if engineRunning != said.engineRunning { engineRunning = said.engineRunning }
    }

    /// Turns the Carrier switch of `repo` on or off on the host (`watchProject`, `unwatchProject`) and keeps what it answers: the list as saved and what its engine did with it. A refusal (the engine's schema,
    /// a host older than the app) is `watchFailure`, in words, and nothing changes.
    public func setWatching(_ on: Bool, repo: String) async {
        do {
            let saved = on ? try await host.watchProject(repo) : try await host.unwatchProject(repo)
            watchedRepos = saved.repos
            watchOutcome = saved.outcome
            // a stopped engine is the only one that answers it was not there to ask
            engineRunning = saved.outcome != .nobody
            watchFailure = nil
        } catch {
            watchFailure = words(error)
        }
    }

    /// The Carrier switch of a project whose repository is `repo` (nil: it has no GitHub origin), from what this model's host said.
    public func watchRow(repo: String?) -> ProjectWatchRow {
        projectWatchRow(repo: repo, repos: watchedRepos, configMissing: watchConfigMissing, engineRunning: engineRunning, outcome: watchOutcome, failure: watchFailure, bundle: bundle, locale: locale)
    }

    /// What stopping the watch of `repo` says: the epics of it that stop, which only a host that is this Mac's snapshot knows (`epics`), else that it is not known, and whether the change applies at once.
    public func stopWatchingWords(epics: RepoEpics?) -> String {
        removalText(hostIsHere ? epics : nil, appliesNow: engineRunning, bundle: bundle, locale: locale)
    }
}

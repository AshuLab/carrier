import Foundation

// The questions asked before a worktree or branch goes, and the counts said beside them (docs/macos/projects.md): each answer carries exactly the removals it names.

/// A question asked before something goes, with one button per answer.
public struct RefQuestion: Equatable, Sendable {
    public struct Answer: Equatable, Sendable {
        public let title: String
        public let removals: [RefRemoval]
    }

    public let title: String
    public let message: String
    public let answers: [Answer]
}

/// The question of one row's trash, from what its check found: what is deleted, what is lost and what stays.
public func refQuestion(_ ref: ProjectRef, defaultBranch: String?, bundle: Bundle? = nil, locale: Locale = .current) -> RefQuestion {
    let check = ref.check ?? ProjectRef.Check(verdict: .unchecked)
    let name = ref.title(bundle: bundle, locale: locale)
    let main = defaultBranch ?? "main"
    let base = RefRemoval(id: ref.id, sha: ref.sha, dirty: check.dirty > 0 ? check.dirty : nil, hidden: check.hidden ? true : nil, stop: ref.open ? true : nil)
    var says: [String] = []
    func answer(_ title: String, _ change: (inout RefRemoval) -> Void = { _ in }) -> RefQuestion.Answer {
        var removal = base
        change(&removal)
        return RefQuestion.Answer(title: title, removals: [removal])
    }
    switch ref.place {
    case .main:
        says.append(Copy.projectsRefsSaysMain(branch: main, bundle: bundle, locale: locale))
        if check.onlyHere > 0 { says.append(Copy.projectsRefsSaysCommits(count: check.onlyHere, bundle: bundle, locale: locale)) }
        return RefQuestion(title: Copy.projectsRefsAskDelete(name: name, bundle: bundle, locale: locale), message: says.joined(separator: "\n"), answers: [answer(Copy.projectsRefsAnswerSwitch(branch: main, bundle: bundle, locale: locale))])
    case .worktree:
        if ref.open { says.append(Copy.projectsRefsSaysStops(bundle: bundle, locale: locale)) }
        if check.dirty > 0 { says.append(Copy.projectsRefsSaysLostFiles(count: check.dirty, bundle: bundle, locale: locale)) }
        if check.hidden { says.append(Copy.projectsRefsSaysHidden(bundle: bundle, locale: locale)) }
        says.append(check.env.isEmpty ? Copy.projectsRefsSaysIgnored(bundle: bundle, locale: locale) : Copy.projectsRefsSaysEnv(files: check.env.joined(separator: ", "), bundle: bundle, locale: locale))
        if ref.session != nil {
            says.append(Copy.projectsRefsSaysSessionStays(bundle: bundle, locale: locale))
            if ref.sessionBranch { says.append(Copy.projectsRefsSaysSessionIfBranch(bundle: bundle, locale: locale)) }
        }
        if check.onlyHere > 0 {
            says.append(ref.branch == nil ? Copy.projectsRefsSaysCommits(count: check.onlyHere, bundle: bundle, locale: locale) : Copy.projectsRefsSaysCommitsIfBranch(count: check.onlyHere, bundle: bundle, locale: locale))
        }
        let lost = check.dirty > 0 || check.hidden || (ref.branch == nil && check.onlyHere > 0)
        var answers: [RefQuestion.Answer] = []
        let folder = ref.open ? Copy.projectsRefsAnswerStop(bundle: bundle, locale: locale) : lost ? Copy.projectsRefsAnswerRemoveAnyway(bundle: bundle, locale: locale) : Copy.projectsRefsAnswerRemove(bundle: bundle, locale: locale)
        answers.append(answer(folder))
        if ref.branch != nil, ref.isDefault == false {
            let both = ref.open ? Copy.projectsRefsAnswerStopBoth(bundle: bundle, locale: locale) : lost || check.onlyHere > 0 ? Copy.projectsRefsAnswerRemoveBothAnyway(bundle: bundle, locale: locale) : Copy.projectsRefsAnswerRemoveBoth(bundle: bundle, locale: locale)
            answers.append(answer(both) { $0.branch = true })
        }
        return RefQuestion(title: Copy.projectsRefsAskRemove(name: name, bundle: bundle, locale: locale), message: says.joined(separator: "\n"), answers: answers)
    case .origin:
        says.append(Copy.projectsRefsSaysForEveryone(bundle: bundle, locale: locale))
        if check.onlyHere > 0 { says.append(Copy.projectsRefsSaysCommits(count: check.onlyHere, bundle: bundle, locale: locale)) }
        return RefQuestion(title: Copy.projectsRefsAskDeleteOrigin(name: name, bundle: bundle, locale: locale), message: says.joined(separator: "\n"), answers: [answer(Copy.projectsRefsAnswerDeleteOrigin(bundle: bundle, locale: locale))])
    case .branch:
        if ref.isDefault {
            return RefQuestion(
                title: Copy.projectsRefsAskDeleteLocal(name: name, bundle: bundle, locale: locale), message: Copy.projectsRefsSaysDefault(name: name, bundle: bundle, locale: locale),
                answers: [answer(Copy.projectsRefsAnswerDeleteLocal(bundle: bundle, locale: locale))])
        }
        let done = check.verdict == .safe
        if done { says.append(Copy.projectsRefsSaysMerged(branch: main, bundle: bundle, locale: locale)) }
        if let pull = check.pullRequest, ref.origin != nil, pull.state == .open || pull.state == .draft {
            says.append(Copy.projectsRefsSaysClosesPr(number: String(pull.number), bundle: bundle, locale: locale))
        } else if ref.origin != nil {
            says.append(Copy.projectsRefsSaysOnOrigin(bundle: bundle, locale: locale))
        }
        let lost = done == false && check.onlyHere > 0
        if lost { says.append(Copy.projectsRefsSaysCommits(count: check.onlyHere, bundle: bundle, locale: locale)) }
        if ref.sessionBranch { says.append(Copy.projectsRefsSaysSessionGone(bundle: bundle, locale: locale)) }
        var answers: [RefQuestion.Answer] = []
        if let origin = ref.origin {
            answers.append(answer(Copy.projectsRefsAnswerDeleteLocal(bundle: bundle, locale: locale)))
            answers.append(answer(Copy.projectsRefsAnswerDeleteBoth(bundle: bundle, locale: locale)) { $0.origin = origin })
        } else {
            answers.append(answer(lost ? Copy.projectsRefsAnswerDeleteAnyway(bundle: bundle, locale: locale) : Copy.projectsRefsAnswerDelete(bundle: bundle, locale: locale)))
        }
        return RefQuestion(title: Copy.projectsRefsAskDelete(name: name, bundle: bundle, locale: locale), message: says.joined(separator: "\n"), answers: answers)
    }
}

/// The question of several picked rows, all of them checked. A picked worktree keeps its branch and nothing on origin is deleted; with work to lose among them,
/// taking only the rest is the first answer. `size` is what their folders take.
public func refsQuestion(_ refs: [ProjectRef], size: Int, defaultBranch: String?, bundle: Bundle? = nil, locale: Locale = .current) -> RefQuestion {
    // one that git could not read is refused by the host, so it is not asked for
    let refs = refs.filter { $0.check?.unread != true }
    let lost = refs.filter(\.loses)
    let safe = refs.filter { $0.check?.verdict == .safe && $0.loses == false }
    let elsewhere = refs.filter { $0.origin != nil && $0.place == .branch && $0.loses == false && $0.check?.verdict != .safe }
    let trees = refs.filter { $0.place == .worktree }
    var says: [String] = []
    if safe.isEmpty == false { says.append(Copy.projectsRefsBatchSafe(count: safe.count, branch: defaultBranch ?? "main", bundle: bundle, locale: locale)) }
    if elsewhere.isEmpty == false { says.append(Copy.projectsRefsBatchOrigin(count: elsewhere.count, bundle: bundle, locale: locale)) }
    if lost.isEmpty == false { says.append(Copy.projectsRefsBatchLost(count: lost.count, bundle: bundle, locale: locale)) }
    if trees.isEmpty == false {
        says.append(Copy.projectsRefsBatchFolders(folders: Copy.projectsRefsFolderCount(count: trees.count, bundle: bundle, locale: locale), size: formatDiskSize(size), bundle: bundle, locale: locale))
        let env = Set(trees.flatMap { $0.check?.env ?? [] }).sorted()
        if env.isEmpty == false { says.append(Copy.projectsRefsBatchEnv(files: env.prefix(10).joined(separator: ", "), bundle: bundle, locale: locale)) }
    }
    says.append(Copy.projectsRefsBatchNothingOrigin(bundle: bundle, locale: locale))
    func removals(_ list: [ProjectRef]) -> [RefRemoval] {
        list.map { RefRemoval(id: $0.id, sha: $0.sha, dirty: $0.check.flatMap { $0.dirty > 0 ? $0.dirty : nil }, hidden: $0.check?.hidden == true ? true : nil) }
    }
    var answers: [RefQuestion.Answer] = []
    if lost.isEmpty {
        answers.append(.init(title: Copy.projectsRefsBatchAll(count: refs.count, bundle: bundle, locale: locale), removals: removals(refs)))
    } else {
        let sound = refs.filter { $0.loses == false }
        if sound.isEmpty == false { answers.append(.init(title: Copy.projectsRefsBatchSound(count: sound.count, bundle: bundle, locale: locale), removals: removals(sound))) }
        answers.append(.init(title: Copy.projectsRefsBatchLosing(count: refs.count, bundle: bundle, locale: locale), removals: removals(refs)))
    }
    return RefQuestion(title: Copy.projectsRefsBatchTitle(count: refs.count, bundle: bundle, locale: locale), message: says.joined(separator: "\n"), answers: answers)
}

/// The question of Clean up: only what is still safe goes, and a session's worktree keeps its branch.
public func cleanUpQuestion(_ refs: [ProjectRef], defaultBranch: String?, bundle: Bundle? = nil, locale: Locale = .current) -> RefQuestion {
    let removals = refs.map { RefRemoval(id: $0.id, sha: $0.sha, branch: $0.place == .worktree && $0.session == nil && $0.branch != nil ? true : nil, safeOnly: true) }
    return RefQuestion(
        title: Copy.projectsRefsCleanQuestion(count: refs.count, bundle: bundle, locale: locale), message: Copy.projectsRefsCleanSays(branch: defaultBranch ?? "main", bundle: bundle, locale: locale),
        answers: [.init(title: Copy.projectsCleanUp(bundle: bundle, locale: locale), removals: removals)])
}

/// "2 worktrees · 1 branch", or "Nothing".
public func refHoldsWords(worktrees: Int, branches: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let words = [
        worktrees > 0 ? Copy.projectsRefsWorktreeCount(count: worktrees, bundle: bundle, locale: locale) : nil,
        branches > 0 ? Copy.projectsRefsBranchCount(count: branches, bundle: bundle, locale: locale) : nil,
    ].compactMap { $0 }
    return words.isEmpty ? Copy.projectsRefsNothing(bundle: bundle, locale: locale) : words.joined(separator: " · ")
}

/// What Clean up takes: "1 worktree (4.9 GB) and 19 branches".
public func finishedWords(_ refs: [ProjectRef], size: Int, bundle: Bundle? = nil, locale: Locale = .current) -> String {
    let trees = refs.filter { $0.place == .worktree }.count
    let branches = refs.count - trees
    var folders = trees > 0 ? Copy.projectsRefsWorktreeCount(count: trees, bundle: bundle, locale: locale) : ""
    if trees > 0, size > 0 { folders = Copy.projectsRefsWithSize(words: folders, size: formatDiskSize(size), bundle: bundle, locale: locale) }
    let names = branches > 0 ? Copy.projectsRefsBranchCount(count: branches, bundle: bundle, locale: locale) : ""
    if trees > 0, branches > 0 { return Copy.projectsRefsFinishedBoth(worktrees: folders, branches: names, bundle: bundle, locale: locale) }
    return trees > 0 ? folders : names
}

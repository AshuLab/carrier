import Foundation

/// The optional requests an engine can answer, and the sessions service's own (`agents` onwards). A name this app does not know is dropped, so a newer engine never breaks an older app.
public enum Capability: String, CaseIterable, Sendable {
    case sessions, events, epic, files, fileDiff, availableRepos, availableReposPaged, resumeEpic, resumeFromStage, resumeReviewerOptions, recoverEpic, dismissEpic, reload
    case agents, list, open, resume, send, answer, interrupt, setOption, agentOptions, close, archive, delete, deletePreview, stop
    case workspace, fetch, suggestName, checkName, githubRepos, repoBranches, health, providers, plan, reasoning, rename, regenerateTitle, regenerateTitles, usage, usageOverride, accountIdentity, accountPalette, switchAgent, stopTask, worktreeStart, fetchIfStale, listsRev, projects, worktreeIntegration, textGenerators, config, engineConfig, extraReviewers, skills, skillList, skillCreate, hostInfo, listProjects, listDirectory, projectIcons, deleteProjectFolder, projectsV2, liveUpdates, offers, harnessModels, projectsNotices
}

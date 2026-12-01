# One clone per project, shared with the engine

Status: spec

## Problem

The way Carrier makes, keeps and chooses projects has no order, and Diego sees it in three places at once.
The same repository, `AshuLab/carrier`, is cloned in `~/DG-Projects/AshuLab/carrier`, which is the one registered in `projects.json`, and in `~/.carrier/chat/projects/AshuLab/carrier`, which is not registered and which 32 sessions have used since the first one on 18 November; the engine, besides, keeps a folder of its own for the clones of the repositories it watches, `engine/repos/AshuLab`.
Eighteen sessions went to the registered clone and thirty-two to the other, mixed from 23 to 27 November and only the second since the 27th, so the Worktrees and disk group of the project's page shows only the main clone and none of the worktrees that sessions have made.
The picker that chooses where to work shows the repository twice with the same name and the same icon, once among the suggested folders (the unregistered clone) and once among the person's repositories (the registered one), and nothing tells them apart.
The causes are written down: [0041](../adr/projects/0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) identifies a project by its folder and leaves a folder chosen with Open a folder as a plain workspace, the check for a repository that is already a project compares folders and not repositories, `docs/specs/projects.md` leaves out of scope detecting a repository cloned somewhere Carrier does not know, and the engine keeps clones of its own that [0015](../adr/projects/0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md) wanted apart from the chat's.
We will know it is fixed when a repository is one project on one clone, the sheet that chooses where to work never offers it twice, the project's page lists every worktree of that clone with what it takes on disk, and the engine cuts its epics' worktrees from that same clone.

## Solution

Carrier has one clone per repository, the project's own folder, and the chat and the engine both start from it, so that Carrier knows where every worktree is, shows what it takes and decides where a clone is made ([0061](../adr/projects/0061-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md), [0062](../adr/projects/0062-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md)).

**Projects.**
Every folder a person uses is a project, a repository or not, so there is no plain workspace and a session never works where the project's page cannot see it.
A folder chosen with Open a folder, a path typed in the field, a clone and a new project all become an entry of `projects.json`; in Settings it happens at once and in a new session with the first message, as [0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md) has it.
A folder that is not a git repository is a project with no worktrees group, no base branch, no remote and no Carrier switch, and Carrier notices when it becomes a repository.
A repository is at most one project, matched by the `origin` of the clone: the forms of one address (`https` and `ssh`, with or without `.git`, in any case) are one, only `origin` is looked at, and a fork whose origin is the person's own copy is another repository.
Pasting the address of a repository that is a project, or the path of its folder, chooses that project with the words "Already a project", and nothing is cloned or added; the check runs before a clone, before an add and before a repository is offered.
Two projects whose worktree folder would be the same (`<owner>/<repo>`, or `local/<folder name>` with no GitHub origin) are still refused, with the reason.

**The sheet that chooses where to work.**
It is the one sheet of Add project in Settings and of New Session, about 700 points wide through `windowSheetSize(maxWidth: 700)`, drawn with the spacing and radius steps of `design/tokens.json` and looked at in light and dark.
It has a field that takes a pasted address, a search or a path, and under it the groups Projects and Your repositories, as cards with an uppercase header, as in Settings; the folders used lately are no longer listed, and a repository that is a project is shown once, among the projects.
A row is a tile, a title, one line of detail with the `owner/repo` (or "local") and the folder, and at its trailing side a quiet text with the size and the last activity and, on hover or when selected, a quiet `Use` (or `Clone…` for a repository).
A project that Carrier watches has a small teal eye by its name.
An orange chip appears only when something asks for the person: a worktree with work that is not pushed, or a folder that is not found, which also offers `Locate…`; orange, never red, as [the guide](../ui.md) has it.
The branch, the worktrees and the disk stay on the project's page and are not in the row.
Pasting an address or a path answers with a result card: the tile, the name, public or private, the description when there is one, the folder it will be saved in with `Change…` for that clone only, and one accent button (`Clone and add`, `Use`, `Add as project`), which is the only accent button of the sheet.
The footer has `Open a folder…` and `New project…` as quiet buttons and `Cancel`, and the line that says where new clones go, with `Change…`.

**The projects folder.**
New clones and new projects go to `~/.carrier/projects`, at the top of the Carrier folder and owned by neither process, and no longer to `chat/projects`; `projectsFolder` in `chat.json` stays as its default.
The Projects page ends with the line that says where new clones go, as it does today.

**The engine.**
The engine takes the clone of a watched repository from `projects.json`, read-only, and no longer uses `engine/repos` for a project.
Each epic starts in a new worktree that the engine cuts from the project's clone; that worktree is the tree `ship` is given and drains in, and the engine removes it when the epic ends.
Carrier never changes the project's own folder, not its branch nor its files nor its index; it only fetches in it and lists and prunes worktrees through it, so the person's work there and an epic never meet.
A repository is watched only if it is a project: the Carrier switch on a project's page is the way, and an entry of `engine.json`'s `repos` with no project behind it is refused with a reason that says to add it as a project.

**The Repos page.**
The Add repo picker of Settings' Repos page offers only the projects that have a GitHub origin and are not watched yet, and an `Add project…` that opens the sheet that chooses where to work, so that a repository that is not a project is made one before it is watched; the page's other rows stay as they are.
The commands of the CLI that add a repository to `engine.json`, such as `carrier config`, are refused by the same check as any entry with no project behind it.

**The project's page.**
Worktrees and disk lists every worktree of the repository that git reports for the clone, wherever it lives, with its size: the sessions', the epics' and the reviewers'.
The ones of an epic or of a reviewer have no way to be removed and say that the engine removes them when the epic ends; Clean up and Remove keep to the sessions' worktrees.

Nothing is migrated: the clones that exist, under `engine/repos` and `chat/projects`, stay where they are and the person sorts them out, and no old session or clone is looked for.

## Scope

1. As Diego, pasting the address of a repository that is already a project, in any of its forms, answers "Already a project" with that project's folder and a `Use` button, and clones nothing.
2. As Diego, typing the path of a project's folder answers the same, and typing the path of a folder that is not a project answers a card with `Add as project` in Settings and `Use this folder` in a new session.
3. As Diego, a folder that is not a git repository becomes a project like any other, its page shows no worktrees group, no Carrier switch and no remote, and says why in one line.
4. As Diego, a folder that was not a git repository and becomes one shows its repository's page the next time the page opens, and from then on the repository is matched like any other.
5. As Diego, pasting the address of a repository that is not a project shows a card with the folder it will be saved in, `~/.carrier/projects/<owner>/<repo>` by default, and a `Change…` that changes that clone only, before I press `Clone and add`.
6. As Diego, in Settings a clone appears in the list as cloning with its progress and does not hold the sheet, and a clone that fails shows its reason in its row.
7. As Diego, in a new session a clone only fills the plan and nothing is cloned or written until the first message, and the folder becomes a project when the preparation succeeds.
8. As Diego, the sheet lists my projects first and then my repositories that are not projects, never lists the folders I used lately, and never shows one repository twice.
9. As Diego, each row says in one line what it is and where it is, so that two projects with the same name can be told apart by their folder.
10. As Diego, a project that Carrier watches shows a small teal eye, and a project with work not pushed in a worktree shows an orange chip that says so.
11. As Diego, a project whose folder is gone shows an orange "not found" chip and a `Locate…` button, and its tile is grey.
12. As Diego, the sheet looks right in light and in dark, with the person's text size, and shows one accent button at a time.
13. As Diego, the Projects page says where new clones go and changes it with `Change…`, and the default is `~/.carrier/projects`.
14. As Diego, an entry of `engine.json`'s `repos` that is not a project is refused with a reason that says to add it as a project, in the doctor and wherever the config is checked.
15. As Diego, turning on the Carrier switch of a project makes the engine start its epics from that project's folder, and an epic's work never changes the branch, the files or the index of that folder.
16. As Diego, an epic of a watched project runs in a worktree of its own that the engine removes when the epic ends, and my own folder can be on any branch with any uncommitted changes while it runs.
17. As Diego, the project's page lists every worktree of the repository, mine and the engine's, with the size of each, and an epic's or a reviewer's worktree says that the engine removes it when the epic ends and has no Remove.
18. As Diego, two projects whose worktree folder would be the same are still refused with the reason.
19. As Diego, the Add repo picker of the Repos page lists only my projects with a GitHub origin that are not watched yet, offers `Add project…` for a repository that is not a project, and never adds an entry that would be refused.

## Decisions

The decisions are the ADRs [0061](../adr/projects/0061-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md) and [0062](../adr/projects/0062-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md), the glossary entries of Workspace, Project, Projects folder and Base folder, and what follows.

An origin is matched by a pure function that takes two addresses and says whether they are one repository: host, owner and name compared without case, `.git` and a trailing slash dropped, `https` and `ssh` (`git@github.com:owner/name`) the same, any other host never equal to GitHub's; a value that is not an address matches nothing, and an empty one matches nothing.
It exists in TypeScript for the host and in Swift for the sheet, as `checkProjectFolder` does, and both run against one table of cases.

The engine's clone comes from one function that every place that computed `join(places.repos, repo)` asks instead: `GitWorkspaces.clonePath`, the forge's working directory, the doctor and the file diffs of the control socket.
It reads `projects.json` each time and answers none for a repository with no project, which is a refusal and never a clone made on the side.

The worktree of an epic is made by `prepareAuthor` detached at `origin/<default branch>` after a fetch, in a directory that is named after the repository inside one that is named after the epic (`<engine>/worktrees/epic-<n>/<repo>`), so that two epics never share a directory and the folder reads as the repository's in `git worktree list`; its path is kept in the epic's `workspace` as the engine does today, and the engine removes it with the worktrees it made.
`ship` cuts the epic branch from `origin/<base>` inside it, as it does, and nothing in `ship` changes.
The engine's `ship` prompt stops telling `ship` to "worktree this epic": 0.32.0 has no such thing and ignores it, and 0.31.0 would make a second worktree beside the engine's.
`ship` puts the lane worktrees of a parallel batch where the repository's `solve.md` says, named after the folder of the project's clone and not after the epic's worktree, so the engine finds them by what `git worktree list` reports, as the folders `<feature>--lane-<N>` of the epic's feature, and its end-of-epic cleanup removes the ones with no work nowhere else, as it does for the worktrees beside the epic's today ([the findings](../research/epic-worktree-from-the-projects-clone.md)).

A fetch or a worktree prune that fails for a lock held by the other process is tried once more after a short wait, in the host and in the engine, and when it fails again the reason is said in words.

The host lists the worktrees of a project from `git worktree list` on its clone without the filter by Carrier's worktrees folder, and tells the kind of each by where it lives and by the session that made it: a session's worktree has its session, an epic's or a reviewer's is under the engine's worktrees and reviews folders, and any other is shown as one the person made, with its size and without removal or the words about the engine.

The projects folder default is `projects/` in `CarrierPlaces` (TypeScript and Swift) and not under `chat/`, the chat host's refusal of folders inside `engine/` and its own `state`, `logs` and `worktrees` stays as it is, and `projectsFolder` keeps its role.

Testing seams, by story.
Stories 1 and 2: the origin function on its table in `folder.test.ts` and `WorkspaceSourcesTests`, and the sheet's model for "Already a project" in `ProjectSheetTests` and `NewSessionTests`.
Story 3 and 4: `ProjectPage` in the project's model tests (`ProjectWorktreesTests`, `ProjectsListTests`) for a folder with no repository, and a host test in `sessions.test.ts` with a real folder for the page that appears when it becomes one.
Stories 5 to 7: `projects.test.ts` for a clone from Settings and its progress, `sessions.test.ts` with `FakeGit` for the plan that clones and registers on success and not on failure or cancel, and `NewSessionTests` for what the sheet shows before the clone.
Stories 8, 9, 10, 11 and 13: `ProjectSheetTests` for the sections, the rows and the chips as a pure model, `ProjectsListTests` for what a row says, and `WorkspaceSourcesTests` for the destination and the write of `projectsFolder`.
Story 12: no automated test, as the rest of the shell's views; it is looked at in light and dark and at two text sizes with `--smoke-window` and the fixtures, following the `macos-ui-change` skill, and `docs/ui.md` is updated with the sheet.
Story 14: `config/load.test.ts` for the refusal, `doctor.test.ts` for the check.
Stories 15 and 16: the `Workspaces` port with its fake in `src/execution/fake.ts` for what the engine asks for and removes, and `git-workspaces.integration.test.ts` against a real repository, with a project's folder on a branch and with uncommitted changes, checking that after `prepareAuthor` and the end of an epic its branch, its files and its index are as they were and the epic's worktree is gone.
Story 17: `sessions.test.ts` and `git.integration.test.ts` for the listing and the kinds, `ProjectWorktreesTests` for the words and for the absence of Remove.
Story 18: `names.test.ts`, which already covers the clash.
Story 19: the Repos page's model in `RepoListTests` for what the picker offers, and `config/load.test.ts` plus the CLI command's test for the refusal.

## Out of scope

Moving, importing or merging the clones and the sessions that exist today, the engine's under `engine/repos` and the chat's under `chat/projects`.
Removing an epic's worktree from the project's page, and marking the engine's worktrees as its own so that the page could.
Running two epics of one repository at once: `ship` stops when another epic's lane worktrees stand, and that stays.
Naming worktree folders by a project's id, so that two folders with the same name and no GitHub origin would not clash; the refusal with the reason stays.
Scanning the disk for clones that Carrier does not know.
Changing `ship`, or how the engine runs an epic beyond where it works.
A setting to run an epic in the project's own folder.
Creating the repository on GitHub for a new project, and watching a repository that is not a project.

## Closed questions

The spike of #1656 ran them against the real skill and a throwaway repository; the evidence is [the findings](../research/epic-worktree-from-the-projects-clone.md).

Does `ship` take `<repo>` for its lane worktrees' path from the name of the directory it runs in, as `docs/research/shared-root.md` says it does, when that directory is a worktree whose parent is named after the epic?
Observed, not proven: the skill's text says only "the repository directory's name", and in four runs of a real agent against 0.32.0's text, where the clone's folder and the epic's worktree folder had different names, it took the folder of the main clone (the parent of git's common directory) every time and never the epic's folder.
The lanes are then at `<solve root>/worktrees/<clone's folder name>/<feature>--lane-<N>`, but it is one model's reading of ambiguous text, so nothing here depends on it: the directory stays `epic-<n>/<repo>` for readability, and the engine finds lanes by what git reports and not by a path it computes.
What would settle it is a real `ship` run that makes a lane from an epic's worktree whose folder name differs from its clone's, or a line in the skill that says which directory it means.

Does the engine run two epics of one repository at once today, and if it does, does `ship`'s stop for another epic's lane worktrees, which any worktree of the same repository shows, make the second one stop?
It does run them: `reserve` counts only the limit of concurrent epics, never the repository.
`ship` 0.32.0 stops only for another epic's lane worktrees, or a worktree holding its own branch, so two epics of one repository run side by side until one makes lanes, and from then on a second one stops, which is the "Running two epics of one repository at once" line of Out of scope.
0.31.0's first check is wider: it counts any other epic's worktree, which includes the engine's own `epic-<n>` worktree of another epic, so a stage run by 0.31.0 may stop for a second epic from the start; that was read in the skill's text and not tried.
The lanes stay until `land` or the engine's cleanup removes them, which is why the cleanup finds them as the decision above says.

Is the version of Solve that the engine runs the one whose `ship` always drains in the shared tree, 0.32.0, or an older one that made a worktree for the epic?
Either, by account: the version is the one Claude Code loads for the `CLAUDE_CONFIG_DIR` of the account the stage runs as, so accounts of one machine can differ (on the day of the spike most ran 0.32.0 and one ran 0.31.0).
Neither is asked to make the epic's worktree, so `prepareAuthor` makes it and the prompt stops asking for one, as the decision above has it.

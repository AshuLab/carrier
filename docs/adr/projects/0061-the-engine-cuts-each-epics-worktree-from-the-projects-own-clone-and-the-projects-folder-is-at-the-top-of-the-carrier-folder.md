# 0061 - The engine cuts each epic's worktree from the project's own clone, and the projects folder is at the top of the Carrier folder

- Status: accepted; amends [0015](0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md) (the engine's clone and the chat's are two), [0034](../config/0034-the-carrier-folder-keeps-edited-files-at-the-top-and-splits-each-process-folder-by-lifecycle.md) (the layout of the Carrier folder) and [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) (where a clone goes by default, and that watching is a switch on a project)
- Date: 2026-12-01

## Context

A repository that Carrier watches has had two clones on the machine, the engine's under `engine/repos/<owner>/<repo>` and the person's, and since a person can also add any folder as a project there can be a third.
[0015](0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md) kept them apart on purpose: the engine runs an epic unattended for hours in its clone and a conversation of the person's must not edit there.
The cost showed up in use: the same repository lived in two or three folders, the project's page listed only the worktrees whose base folder is the project's path, so every worktree made on another clone was invisible and nothing cleaned it, and the picker offered the same repository twice.
What the person wants is one clone per repository that the chat and the engine both start from, so that Carrier knows where every worktree is, shows what each takes on disk and decides where a clone is made, while the person's own folder stays theirs.
The engine's code does very little to its clone: it fetches, lists worktrees, cuts a reviewer's detached worktree, and at the end of an epic removes the worktrees it made and the pushed local branches of the epic; it never checks out, resets, cleans or pulls there.
But the `ship` skill, in the version read here (0.32.0), drains an epic in "the shared tree", which is the directory it is given: it needs `git status` clean there, cuts the epic branch from `origin/<base>` after a `fetch` and switches to it, commits there, and makes only the lane worktrees of a parallel batch.
If that directory were the person's own folder, an epic would change its branch and leave it dirty while it runs.
`ship` stops when `git worktree list` shows another epic's lane worktrees, which any worktree of the same repository does, so two epics of one repository do not drain at once in one clone today either.

## Decision

The engine works from the project's own clone and never in it.
It stops computing `engine/repos/<owner>/<repo>` and asks for the clone of a repository, which is the folder of the project in `projects.json` whose origin is that repository; it reads `projects.json` and never writes it.
Each epic starts in a new worktree that the engine cuts from the project's clone, and that worktree is the tree `ship` is given and drains in; when the epic ends the engine removes it, as it removes the worktrees it made today.
Carrier never changes the project's own folder: not its branch, not its files, not its index.
It only fetches in it, which changes no file the person sees, and lists and prunes worktrees through it.
The person may change it whenever they choose, and an epic does not care what state it is in, because it never works there.

A repository is watched only if it is a project.
The Carrier switch on a project's page is the way to watch, and an entry of `engine.json`'s `repos` with no project behind it is refused with a reason that says to add it as a project, instead of being cloned on the side.

The projects folder, where Carrier makes a clone or a new project when the person does not choose another place, is `projects/` at the top of the Carrier folder, `~/.carrier/projects` by default, and no longer `chat/projects`.
It is owned by neither process: the chat host clones and creates there, the engine fetches and cuts worktrees there, and the person works there.
`chat.json`'s `projectsFolder` stays as its default and can be changed.
The chat host's refusal of folders inside `engine/` and its own `state`, `logs` and `worktrees` stays, and `projects/` is outside them.

The project's page lists every worktree of the repository that git reports for the clone, wherever it lives: the sessions', the epics' and the reviewers'.
The ones of an epic are shown with what they take on disk and without a way to remove them, with the words that the engine removes them when the epic ends.
Only the engine removes its own worktrees, and the page's Clean up and Remove keep to the session worktrees they take today.
A session of a project works where the person chose, the base folder or a worktree, as today; nothing about the engine asks it to keep out of the base.

Nothing is migrated: the clones that exist, the engine's under `engine/repos` and the chat's under `chat/projects`, stay where they are and the person sorts them out.

## Alternatives considered

Keeping the engine's own clone and showing both as one project.
It changes nothing on disk or in the engine, and it leaves the person with two clones to fetch and to pay for, and the worktrees of the other clone still out of sight.

Running `ship` in the project's own folder, as the engine does with its clone today.
It is the least change and it makes the person's folder the working directory of an unattended agent: its branch switched, its tree dirty, and no use of the folder while an epic runs.

One permanent worktree of the engine's per repository, in which every epic of that repository drains in turn.
It keeps the person's folder free and puts the work of different epics in one directory, which `ship`'s own check for another epic in flight is written to avoid.

Stashing the person's changes before `ship` and popping them after.
`ship` runs for hours while the person goes on editing in the same folder, so the pop meets new changes, the stash list is shared by every worktree of the repository, and a stash that fails halfway hides work.

Making the engine wait, and say why, when the project's folder has uncommitted changes.
It was the answer while `ship` was going to run in that folder, and it is not needed once it does not.

Having the engine clone from the person's folder into a copy of its own that shares git's objects.
It keeps the unattended work off the person's checkout and gives two folders to keep in line, which is the order the person wants to end.

Keeping the projects folder inside the chat's folder.
It follows [0034](../config/0034-the-carrier-folder-keeps-edited-files-at-the-top-and-splits-each-process-folder-by-lifecycle.md)'s rule that a process writes only in its own folder, and a clone that two processes use and that holds the person's unpushed work is not work of the chat that a cleanup of the chat's folder may take.

A projects folder outside `~/.carrier`.
It would keep the person's clones apart from Carrier's own state, and the person chose to have it in the Carrier folder.

Letting the page remove an epic's worktree by its integration, as it does a session's.
A worktree just made for an epic has no commits of its own and reads as In main, so Clean up could remove the one an epic is working in.

## Consequences

The engine reads one more file of another level, `projects.json`, the second exception after `providers.json` to the rule that a process reads only its own level ([0016](../config/0016-carrier-keeps-everything-in-one-folder-with-a-subfolder-per-process.md), [0020](../agents/0020-accounts-live-in-a-file-both-processes-read.md)).
The engine's change is that it makes the worktree an epic drains in, where it used to hand `ship` its clone, and that four places that compute the clone ask the project instead: `GitWorkspaces`, the forge's working directory, the doctor and the file diffs of the control socket.

The Carrier folder has a third kind of top-level folder, `projects/`, that holds the person's work beside the files they edit, and a removal of `engine/` or of the chat's folder no longer takes a clone with it.
A branch cannot be checked out in two worktrees, so an epic branch that the person has checked out in their own folder keeps the engine from using it, and `ship` says so.
The skill says only that `<repo>` is "the repository directory's name"; in the spike's runs an agent took it from the folder of the main clone and not from the directory it ran in ([findings](../../research/epic-worktree-from-the-projects-clone.md)), which is observed behavior and not a guarantee, so the engine does not depend on where the lanes of an epic are and finds them by what `git worktree list` reports.

Fetches and worktree pruning of the chat and of the engine now run on one repository that the person also uses, and nothing coordinates them across processes, so a lock error between two of them can appear; each retries once and says the reason if it fails again.
Two epics of one repository still do not drain at once while one has lane worktrees standing, as with the engine's own clone.

[0015](0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md) loses its sentence that a watched repository has two clones, [0016](../config/0016-carrier-keeps-everything-in-one-folder-with-a-subfolder-per-process.md) and [0034](../config/0034-the-carrier-folder-keeps-edited-files-at-the-top-and-splits-each-process-folder-by-lifecycle.md) lose `repos/` as the engine's own work folder, and [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) loses "the engine's repos are still not offered as workspaces", since a watched repository is a project.

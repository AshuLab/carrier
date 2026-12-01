# 0062 - Every folder a person uses is a project, and a repository is one project

- Status: proposed; amends [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) (a folder chosen with Open a folder stays a plain workspace; a repository already cloned elsewhere is not looked for)
- Date: 2026-12-01

## Context

[0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) identifies a project by its folder's path, lets a folder chosen with Open a folder stay a plain workspace until it is added, and leaves out of its scope detecting that a repository is already cloned somewhere Carrier does not know.
In use that leaves two ways to get the same repository twice and a way to work in a folder Carrier does not track.
Pasting the address of a repository that is already on the Mac clones it again, because the check for a repository that is already a project compares folders and not repositories; and a session on a plain workspace makes worktrees that the project's page does not list, since a project's worktrees are the sessions whose base folder is its path.
The picker then shows the folders used lately beside the person's repositories, so one repository can appear twice with the same name and the same icon.
Refusing two projects whose worktree folder is the same, `<owner>/<repo>` or `local/<folder name>`, already keeps two registered clones of one GitHub repository from existing, and does nothing for a folder that was never registered.

## Decision

Every folder a person works in with Carrier is a project, whether it is a repository or not.
A folder chosen with Open a folder, a path typed in the field, a clone and a new project all become an entry of `projects.json`, with `origin` `added`, `cloned` or `created` as they are today.
A folder that is not a git repository is a project too, and Carrier notices when it becomes one, since a person may start a repository in it later.
There is no plain workspace.

A project is still identified by its folder's path, and a repository is at most one project.
Carrier looks at the origin of a repository before it clones one, adds one or offers one, and when a project already has that origin it uses that project's folder, with the words "Already a project", instead of cloning or adding a second one.
Pasting the address of a repository that is a project, or the path of its folder, chooses that project.

The one sheet that chooses where to work lists the projects and then the person's repositories that are not projects, and no longer lists folders used lately.
A repository that is a project is shown once, among the projects, with its folder and its `owner/repo`, and the destination of a clone is shown before it is made.
In Settings a choice acts at once, and in a new session it only fills the plan and is registered with the first message, as [0018](../sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md) has it.

Nothing is migrated and no old session or clone is looked for.

## Alternatives considered

Identifying a project by its repository and not by its folder.
It is what the person means by "one repository, one project", and it moves what [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) matches by path, the worktrees and the sessions, to a key that a folder with no GitHub origin does not have.

Keeping the plain workspace and adding "Add as project" to it.
It leaves a session able to work where the project's page cannot see it, which is the disorder this decision ends.

Scanning the disk for clones of a repository that Carrier does not know.
It would find the duplicate, and [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) refused to scan folders and the person did not ask for it.

Registering only the folders that are git repositories.
It would leave a folder that is about to become one unseen until it is, and the person wants it to be a project from the start.

## Consequences

`projects.json` grows with every folder the person ever opens, so hiding a project and removing it from Carrier are used more, and "hidden" has to stay out of the picker.
A folder with no repository has no worktree and no origin, so its project's page shows no worktrees and no Carrier switch until it becomes one.
Two folders with the same name and no GitHub origin still share the worktree folder `local/<folder name>`, and are refused with the reason as today.
Matching an origin has to treat the forms of one address as the same: `https` and `ssh`, with or without `.git`, in any case; how a fork and a repository with two remotes match is still to be settled.
The Add as project of a plain workspace is gone from [0041](0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md) and from the spec.

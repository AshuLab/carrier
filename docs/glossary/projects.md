# Projects

**Workspace** - The folder a user session works in: a folder on this Mac the person picks, a GitHub repository the chat clones for them into the projects folder, or a new project it makes there, both when the first message is sent ([0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md)). The sidebar groups sessions by workspace. It is never an epic's worktree. Every workspace is a project's folder, a repository or not, so a session never works where the project's page cannot see it ([0063](../adr/projects/0063-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md)).
_Avoid_: epic checkout.

**Projects folder** - The folder where a new clone or a new project goes by default: a clone at `<owner>/<repo>`, a new project at `local/<name>`. By default `<CARRIER_HOME>/projects`, at the top of the Carrier folder and owned by neither the chat nor the engine, changeable in the chat config ([0062](../adr/projects/0062-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md)). It is not where projects have to live and Carrier does not list what is in it ([0041](../adr/projects/0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md)). It is the person's: Carrier fetches in it and deletes from it only when the person removes a project it made and asks for the files to go ([0040](../adr/projects/0040-deleting-a-project-from-disk-is-only-for-what-carrier-made-and-goes-to-the-trash.md)). It is also where the engine finds the clone of a watched repository, and it is not the engine's `repos/`, which the engine no longer uses for a project.
_Avoid_: workspace folder, clones folder, repos folder, where projects live.

**Project** - A folder the person has registered with Carrier as somewhere they work: one entry of `projects.json` with its path (its identity), name, icon, tags, what a new session starts with there, its actions, and whether it is pinned or hidden from the new session picker ([0041](../adr/projects/0041-a-project-is-an-entry-of-projects-json-identified-by-its-folder.md)). It is added by hand from Settings, or becomes one when a session uses its folder: a clone or a new project made at a first message, or a folder picked with Open a folder, a repository or not. A repository is at most one project, matched by its origin ([0063](../adr/projects/0063-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md)). It is not an epic's repository, though one leads to the other: Carrier watches a repository only if it is a project, by a switch on the project that writes the engine's `repos`, and removing the project does not touch it.
_Avoid_: repo (for the folder; a repo is `owner/name` on GitHub), watched repo, workspace (a session's folder, which is always a project's).

**Project action** - A command the person sets on a project, run by the chat host as a step of the preparation, in the folder of a new worktree or of a fresh clone, and again when the folder of a cleaned worktree comes back. It is kept in `projects.json` and never read from the repository ([0039](../adr/projects/0039-a-projects-actions-are-kept-in-carrier-and-never-read-from-the-repository.md)). It is not run in an epic's worktrees.
_Avoid_: hook (git's word), script, setup.

**Base folder** - The workspace's own folder, as opposed to a worktree made from it. A session that works in the base folder edits the person's own checkout, with whatever branch and uncommitted changes it has. It is also the clone the engine cuts each epic's worktree from, and the engine never works in it, so an epic never changes its branch or its files ([0062](../adr/projects/0062-the-engine-cuts-each-epics-worktree-from-the-projects-own-clone-and-the-projects-folder-is-at-the-top-of-the-carrier-folder.md)).
_Avoid_: main folder, original, source.

**Session worktree** - A git worktree that Carrier creates for a user session, on a new branch named `carrier/<adjective>-<unit>-<place>` and cut from a branch the person picks, so the base folder stays untouched. It lives in the chat folder's `worktrees/`, its name is generated (the person may type another after the `carrier/` prefix) and it is removed with the session ([0014](../adr/projects/0014-a-session-worktree-lives-in-carriers-home-and-dies-with-its-session.md)). It is not an epic's worktree and not a lane.
_Avoid_: workspace copy, sandbox, checkout, epic worktree.

**Worktree integration** - Where the work of a session worktree stands, shown apart from what is happening to it: Merged (the session's pull request is merged), In main, Not pushed, PR open, PR closed or Pushed. It is one word for each worktree, read from git first and from the pull request second, and it is not the worktree's activity (Session open, Uncommitted changes), which can hold at the same time.
_Avoid_: worktree status, clean (it said nothing about integration).

**In main** - The integration of a worktree whose HEAD is already part of the project's remote default branch, by git alone: its work was merged without a squash, or it never had commits of its own. It is not Merged, which is only for a pull request GitHub says is merged.
_Avoid_: merged (that needs a pull request), up to date.

**Start point** - The branch a session worktree is cut from, taken from its remote copy (`origin/<branch>`) by default and from the local branch when the person chooses it.
The default is `worktreeStart` in `chat.json`, the session's own choice is the Remote or Local tab of the branch picker, and a branch that exists only locally can only start from local.
A start point that cannot be reached falls back to the local branch with a notice ([0037](../adr/projects/0037-a-new-worktree-is-cut-from-the-remote-branch-by-default-and-choosing-a-project-fetches-it.md)).
_Avoid_: base branch (that is the base folder's), source branch, parent branch.

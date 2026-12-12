# 0092 - The explorer marks what changed since the session began, from git, and never says who changed it

- Status: proposed
- Date: 2026-12-12

## Context

The tree marks changed files, the panel counts them, the Changes tab draws their diff and a notice tells the person that the open file changed.
All of that needs two answers: changed against what, and changed by whom.

Three baselines were possible.
The branch's `HEAD` loses what the agent already committed; the end of the previous turn (the turn snapshot of [0082](../sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md)) is too fine for a counter that stands for the whole session; the start of the session is what a person means by "what the agent did here".
For the author, the prototype told the agent's edits from the person's own, but the only signals are timing and the agent's tool events, and neither is reliable: a command can edit files, a process can write after the turn ended, an editor can write during one.

## Decision

A file is changed when it differs from the state of the session's folder when the session began, read from git, and the explorer never says who changed it.
The notice for the open file says that it changed, with View changes and Dismiss, and the Changes tab and the marks say the same with no author.
A repository with no commit yet still has a baseline.
A folder with no git has no baseline and so no marks, no counter, no Changes tab and no notice; the explorer says so once and keeps everything else.

## Alternatives considered

Measuring against `HEAD` or the base branch lost because a committed change stops counting the moment the agent commits it, which agents do all the time.
Measuring against the start of the turn lost for the counter, though the notice may still use it.
Telling the agent from the person lost because a label that is wrong now and then is worse than none, and today the agent edits everything.
Keeping copies of the files to give a folder with no git a diff lost because it costs more than the feature is worth.

## Consequences

The marks and the diff depend on keeping a starting point per session: a turn snapshot is taken when a turn ends, so none of those is the state when the session began, and the sessions service has to take one when the first message is sent.
Edits made by the person count as changes like any other, with no way to tell them apart.
If a person later wants to know who wrote a change, it is a new decision that has to bring a reliable signal, not a guess.
A repo with a huge diff against its base pays for it on each read, a cost to measure once the reader is chosen.

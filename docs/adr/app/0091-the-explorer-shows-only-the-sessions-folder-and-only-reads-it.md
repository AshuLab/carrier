# 0091 - The explorer shows only the session's folder and only reads it

- Status: proposed
- Date: 2026-12-12

## Context

A file the agent names in the conversation is a link, and today a click shows it in Finder.
The explorer replaces that click with a panel inside the window, and the first question is how far it reaches: the session's folder, any folder of the Mac, or the folder plus what the agent names elsewhere.
The second is whether it can write.

The agent writes the names in the links, and so a link can point anywhere on the Mac: `/tmp/out.log`, a file of another repository, `~/.ssh/config`.
A panel that opens whatever a link says turns a sentence an agent wrote into a way to read the person's files, and a front-end that lets one folder be browsed through a socket has to say exactly which one.

## Decision

We show only the folder the session works in, which is its workspace or its session worktree, and we only read it.
A link to a file inside that folder opens in the panel.
A link to a path outside it, on This Mac, keeps doing what it does today and shows the file in Finder, with no notice, and ⌥-click shows in Finder whatever the link. A session of another host has no Finder to show it in, so there a path outside the root is not a link at all.
The panel has no way to create, edit, rename, move or delete, and to change a file the person uses Open with the system's app.
Read-only is for now and is revisited once the experience has been iterated; the pieces are built so that adding an action later does not change them.

## Alternatives considered

Any folder of the Mac, with a root selector, was drawn in the prototype and cut: the root is always the same, so the selector had nothing to choose, and it makes every symlink and permission a question.
Opening outside links in the panel with a warning lost because the panel would then show what the session never touched, and the warning is one more thing to read before every click.
An editable panel lost because it makes the app a text editor, with saving, conflicts with the agent's own writes and undo, none of which the problem asks for.

## Consequences

The rule is easy to state and to check: a path is inside the session's folder or it is not.
The boundary has to hold for the real filesystem, so what a read refuses (a symlink out of the folder, a path that climbs out of it) is the job of the sessions service that serves the files, as [0093](0093-the-explorer-reads-through-read-only-requests-of-the-sessions-service-that-name-a-session-and-never-a-path-of-this-mac.md) sets out.
A person who wants to read a file outside the folder still goes to Finder, as before.
Not being able to edit means a person who sees a typo opens another app; that is accepted for now.

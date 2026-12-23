# 0110 - Session drafts and new session drafts are kept by the server

- Status: accepted
- Date: 2026-12-22

## Context

Unsent text and attachments in an active session's box currently live only in memory in `ChatOptions`, and New session holds a single in-memory plan per window that disappears when the app closes and is invisible in the sidebar.
With both macOS and iPhone front-ends connecting to the same host ([0102](../design/0102-the-iphone-app-is-a-native-front-end-that-shares-the-core-and-the-pieces-with-the-macos-app.md)), keeping drafts in local device preferences would split a person's unfinished messages across devices and require a second migration once server sync is needed.
[0103](0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md) already established that per-session UI state (`pinned`, `snoozed`, `seen`) belongs to the sessions service.

## Decision

The sessions service stores both session drafts (unsent text, references and attachments for an existing session) and new session drafts (unsent New session plans with text, references and attachments) in SQLite, scoped to that host.
The service returns active session draft summaries and the host's new session drafts with its list/state, pushes change notices when a draft is saved or deleted ([0076](../server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md)), and accepts requests to upsert and delete them using last-write-wins semantics.
Drafts never expire by the clock; a session draft is cleared when the message is sent or when its session is archived or deleted, and a new session draft is cleared when it is promoted to a real session or discarded.
Clients write drafts with a short debounce and on navigation or shutdown, while showing the draft indicator in the sidebar only for unfocused sessions.

## Alternatives considered

Keeping drafts locally on each device first (in `UserDefaults` or a file under `CARRIER_HOME`) and migrating to the server later: slightly smaller initial diff, but forces a throwaway local persistence layer, leaves Mac and iPhone out of sync, and complicates attachment handling twice.
Syncing drafts through iCloud: keeps the server out of it, but ties Carrier to an Apple account and breaks for remote or non-Apple hosts.

## Consequences

A draft started on the Mac can be seen, resumed or discarded on the iPhone (and vice versa), and survives app restarts.
Each host owns its own drafts; moving a new session draft to a workspace on another host saves it on the target host and removes it from the previous one.
Attachments in a draft rely on the host's attachment storage and must be cleaned up when a draft is discarded so orphaned files do not accumulate.
`PromptDrafts` (`⌘S` saved prompts in the composer) remains local and separate until migrated in a follow-up.

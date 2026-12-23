# Session drafts

Status: sharpening

## Problem

When a person leaves unsent text or attachments in a session's message box and switches to another session, the sidebar gives no sign that work is sitting there, and closing the app or switching devices loses it.
When a person opens New session, configures a workspace and writes a prompt, and navigates away without sending, that work disappears from view unless they remember to go back to the single in-memory New session form — and they cannot hold more than one unsent New session at a time.

## Direction

Both kinds of unsent work — a **session draft** (text or attachments left in an active session's box) and a **new session draft** (an unsent New session plan with text or attachments) — live on the sessions service of the host they belong to, following [ADR 0110](../adr/sessions/0110-session-and-new-session-drafts-are-kept-by-the-server.md) and extending [ADR 0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md).
Every host keeps its own drafts in SQLite, returns them with the session list, notifies connected clients when a draft changes, and exposes requests to save and delete them so macOS and iPhone stay in sync with last-write-wins semantics.
Clients persist changes with a short debounce (~500 ms) and when leaving a session or closing the app, while keeping the sidebar completely quiet for the currently focused session: the draft state appears in the sidebar only once focus leaves that session.

In the sidebar (macOS and iOS):
- **New session drafts** live in a dedicated **Drafts** group pinned at the top of the Sessions list regardless of sort order (`By date`, `By workspace`, `By host`, `By status`), with no count limit.
  Leaving New session with non-empty text or attachments saves it as a draft item showing a preview of the prompt, its workspace/branch and agent; leaving New session empty creates nothing.
  Clicking or tapping a draft resumes it in New session with all fields restored; clearing its text and attachments and leaving removes it automatically; sending promotes it into a real session and removes the draft.
- **Session drafts** keep their session row in place and, only while that session is not focused, show a `Draft` badge on the first line and a one-line preview of the unsent text (or attachment summary) on the second line.
- **Discarding** either kind of draft works directly from the sidebar (a delete icon on hover on macOS, trailing swipe-to-delete on iOS, plus context menu) with no confirmation modal and an immediate **Undo** toast that re-saves the draft if clicked.

Drafts never expire by the clock ([ADR 0019](../adr/sessions/0019-sessions-age-by-the-clock-and-an-automatic-delete-never-removes-unsaved-work.md)): they stay until sent, explicitly discarded, or (for an active session draft) the session itself is archived or deleted.
If a resumed new session draft points to a project or branch that no longer exists, New session still opens with the text and attachments intact and flags the workspace or branch to re-pick.

What we pruned:
- Local-only device storage was cut in favour of server storage from day one so macOS and iPhone share drafts immediately without a later migration.
- Showing a draft badge or border inside the focused session's composer or header was cut because it adds visual noise while typing; draft visibility belongs strictly to unfocused rows in the sidebar.
- Mixing new session drafts into the main list without a heading (V2) and hiding the preview to preserve the branch line (V3) were cut in favour of a top `Drafts` group plus inline preview (V1).

## Out of scope

- Moving `PromptDrafts` (`⌘S` saved reusable prompts in the message box) to the server; it stays local and untouched for now and can be revisited later.
- Real-time collaborative editing or CRDT merging when two devices edit the same draft at the exact same millisecond (last-write-wins with `updatedAt` is enough).
- Automatic expiration or clock-based cleanup of drafts.

## Open questions

None — all product and architectural calls are settled and ready for implementation.

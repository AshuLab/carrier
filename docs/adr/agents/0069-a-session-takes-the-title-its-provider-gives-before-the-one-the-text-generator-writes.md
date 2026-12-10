# 0069 - A session takes the title its provider gives before the one the text generator writes

- Status: proposed; amends [0038](0038-a-text-generator-is-declared-in-providers-json-and-the-chat-host-writes-session-titles-with-it.md) (what writes a title first)
- Date: 2026-12-10

## Context

[0038](0038-a-text-generator-is-declared-in-providers-json-and-the-chat-host-writes-session-titles-with-it.md) has the chat host write a session's title with a local text generator and leaves the first line of the first message when none is chosen or it fails.
It rejected asking the agent's CLI to write the title, because that spends the person's quota and starts a process per title.
It did not look at the title a provider already writes for its own conversations, which costs nothing.

Checked on 2026-12-10, each with a real first message and no tools:

- **Claude** (SDK 0.3.337, CLI behind it): the CLI writes an `ai-title` entry into the conversation's transcript during the first turn, and a `/rename` in the CLI writes a `custom-title` one.
  It was in the file when the turn's `result` arrived.
  The SDK's `getSessionInfo` reads it, but from the process's `CLAUDE_CONFIG_DIR`, and an account has its own.
- **Antigravity** (agy 1.5.x, `agy acp`): sends `session_info_update` with a `title` in the first turn.
  The adapter dropped it.
- **Codex** (app-server 0.175.0): no title.
  `Thread.name` stayed `null`, `thread/name/updated` never came (waited 15 s after the turn) and `preview` is the first message.
  Codex has the notification for a client that names threads; none names them for us.

## Decision

A session's title has this order, first to last: the person's (Rename, and Regenerate title, which the person asked for), the provider's, the text generator's, the first line of the first message.

An adapter that knows its provider's title says it with a `title` event of the runner.
It is the host's own: never stored in the transcript and never shown.
The host takes it as the session's title, with the source `provider`, when the title is still a first line or an earlier provider's.
It never replaces a renamed or a generated title, and never a child's.
A generated title is the person's own doing (Regenerate title) or came from a session whose provider gave none, so a provider's title that arrives later leaves it.

The automatic title of 0038 is written only over a first-line title, as before, so a session whose provider gave one is not sent to the generator.
The generator keeps the sessions whose provider gives none (Codex today) and every session whose provider's title does not arrive.

Claude's adapter reads the title from the transcript file of the account (`<CLAUDE_CONFIG_DIR>/projects/*/<id>.jsonl`, found by the conversation's id), the person's `custom-title` before Claude's `ai-title`, and says it before the `turn_end` of the first turn that ends well, waiting up to about a second for it; later turns look once.
It reads the file and not the SDK's `getSessionInfo`, which would need `CLAUDE_CONFIG_DIR` changed in the host's own environment for each account.
Antigravity's adapter says the title of its `session_info_update`.

## Consequences

A session of Claude or Antigravity has a title that says what it is about with no text generator chosen, and costs nothing.
The titles of those two follow what their providers write, in the language and the style they choose, not the one the prompt of 0038 measured for Spanish and English mixed.
A person who wants the generator's title on such a session asks Regenerate title, which writes over the provider's.

The Claude adapter reads a file format the CLI does not promise (`ai-title`, `custom-title`); a change of it gives no title and the generator or the first line is used, as before.
The first turn of a Claude session that never gets a title ends up to a second later.

The bulk `regenerateTitles` still covers only first-line titles, so it leaves provider ones alone.

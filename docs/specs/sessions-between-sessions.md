# Sessions between sessions

Status: spec
Source: AshuLab/carrier#1982

## Problem

A person who asks an agent to open a session, hand a task to another provider or use its own helpers sees three different things that look like one, and none of them tells how it ended.
On 2026-12-17 an agent created a session, waited with a `sleep` of 21 seconds in a shell, read the session before it had a single message, and the end showed as a plain notice line without the answer: five separate pieces for one event.
The agent improvised the wait because `session_create` says "you are not told when it finishes" and the only wait tool, `delegate_wait`, is for provider runs.
A task handed to another provider has no link to see what happened inside it, a created session and a provider run are drawn differently from each other and from the delegation card, and the person cannot tell from the conversation which of the three they are looking at.
[The prototype](../research/macos-app-design/explorations/sessions-between-sessions.html) is the design source for the cards, the header segments and the answer rows; its replies are made up.
[sessions-an-agent-can-reach](sessions-an-agent-can-reach.md) already gives the agent the tools to create, read, write to and stop sessions and to delegate; this is what is left once they exist.
We know it is solved when an agent that creates a session knows when it ends without polling, the person sees what was handed over and what came back at the moment each happened, and can open either one in a click.

## Solution

There are three kinds of work between sessions, and the product and the tools say so.
A **subagent** is the provider's own helper inside an execution; it keeps the Subagents segment of the window header and has no card.
A **provider run** is `provider_run_start`: a headless session on another account that depends on its parent, takes one task and no message, works in the parent's folder on the parent's host, ends with its parent and is read-only when opened.
A **created session** is `session_create`: independent, in the list under its host, on any account and model, and the person can go on with it once it is idle.
Provider runs and created sessions are one family of cards; [the prototype](../research/macos-app-design/explorations/sessions-between-sessions.html) is the design source for them, for the header segments and for the answer rows, and its replies are made up.

### The tools

Every tool of the sessions MCP is named thing first, then action, and the word "agent" leaves them, because the harnesses have tools of their own called `Agent` and "agents".
The names change at once; nothing keeps the old ones working, and the ADRs and specs written before keep the names they had.

| Tool | Was | What it does | Input |
| --- | --- | --- | --- |
| `capabilities` | `capabilities` | What this session can do and where it runs | - |
| `account_list` | `agents` | The accounts work can go to, with their models and efforts | `host`? |
| `session_list` | `sessions` | The other sessions: title, repository, host, state, whether this one can reach it | `host`? |
| `session_read` | `session_read` | Reads a session | `sessionId` |
| `session_create` | `session_create` | Creates an independent session | `task`, `host`?, `account`?, `model`?, `effort`?, `project`?, `requestId`?, `wake`? |
| `session_send` | `session_send` | Writes to a session; from a voice call, also into the turn that runs, without stopping it | `sessionId`, `message`, `requestId`? |
| `session_stop` | `session_stop` | Stops a session | `sessionId` |
| `project_list` | (new) | The projects registered on this host, for `session_create`'s `project` ([spec](agent-names-the-project-of-a-created-session.md)) | `host`? |
| `session_wait` | (new) | Waits until none of the sessions is working | `sessionIds` (1 to 4), `timeoutMs` (1000 to 45000)? |
| `provider_run_start` | `delegate_start` | Hands one task to an account, tied to this session | `task`, `account`, `model`?, `effort`?, `requestId`? |
| `provider_run_wait` | `delegate_wait` | Waits until none of the runs is working | `runIds` (1 to 4), `timeoutMs` (1000 to 45000)? |
| `provider_run_list` | `delegate_list` | The provider runs of this session | - |
| `provider_run_stop` | `delegate_cancel` | Stops a provider run | `runId` |

`account` was `agent`, and `runIds`/`runId` were `childIds`/`childId`.
Left out, `account` is the creator's own and `host` is this session's.
`host_list` and what `host` does on another host are [sessions-across-hosts](sessions-across-hosts.md); here `host` takes only this session's host, so the names are settled once.
The tools that name a session by id take no host: the id says where it lives.
`session_wait` answers each session's state (working, done, needs approval, error, interrupted) and last message, an id this session cannot reach as one that does not exist, and a session whose preparation failed as error.

### Two rows for each hand-over

Each `session_create` and each `provider_run_start` is drawn as one static card, built with the pieces the delegation card already uses: the work card, its 30 pt line, the mark, the badge and the chevron.
It has no coloured bar and no "online" dot.
It says the kind ("New session" or "Run on"), what was handed over, where it runs and a link; opened, it shows the task, "Runs on" with the account, where it works and the permissions.
It never changes afterwards.
Several hand-overs are several cards: the answers come at different times, so the summary card of "N delegated together" goes away.
The badge of the agent shows only when it is not the chat's own, as mark, provider and model ("Claude · Opus · high"), and never as an account name, which reads as a person.

What comes back is another row of the same component, put into the conversation at the moment it happens: "Answered" or "Failed" when the task ends, and "Needs you" when the session or the run starts waiting for an approval.
Its button says where it goes: "Open session" opens the created session as any conversation, and "View run" opens the provider run read-only, with no composer and a way back to the chat.
A session that finished its first task is only an idle session, not "working", and the person may go on with it.

What is running is not in the conversation but in the window header, next to Subagents and Processes: a segment for provider runs and one for sessions, each opening a list with the state and the same links, and absent when there is nothing.
A call that reads several sessions at once is one tool-group card with a node for each session inside, and the agent answers below it.
`provider_run_wait`, `provider_run_list`, `provider_run_stop` and `session_wait` are not drawn as calls; they update what the person already sees.

### The creator hears once

When the first task of a created session ends, well or not, the sessions service opens one turn in its creator with the answer as its input ([0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md)).
The first task ends when the session is idle for the first time with none of its own agent work running, so an answer that waits for its own subagents is not taken early.
A mark on the created session's row says the creator was told, set once and kept across a restart: a retry, a failed preparation run again, or anything the person does in that session afterwards wakes nobody.
`wake: false` sets that mark when the session is created, for a subject moved there: the creator is not woken, gets no answer and no handback row of the end, and still reaches the session.
A creator closed for being idle is reopened for it.
One that is working or switching its agent gets it when it is idle, with every session that ended meanwhile in that one turn, in the order they ended.
One that was waiting for that session with `session_wait` when it ended gets the answer there and no turn; if that turn is cut off before the wait returned, the answer is a wake again.
One that is archived gets a notice in its transcript and no turn, and one that is deleted gets nothing.
A creator that stops the session itself with `session_stop` gets no wake for it, as a parent that stops its run gets none.
A wake still pending when the host stops is delivered when it comes back.
The input names the session, its id and how it ended, says that the answer was written by that session's agent and not by the person, as a message from another session does today (an `ended` block now, see [message context](../message-context.md)), and cuts the answer at 4000 characters.
The answer stands between `<answer>` and `</answer>`, and any closing tag inside it (`</answer>`, `</ ANSWER >`, `</answer foo>`) is escaped, so it cannot end early; so is the reason a failed task stopped for, which can hold the agent's words.
The title in the input has no quotes or line breaks.
A session that failed says why it stopped, as a run does, and not its own words.
The provider records it as a message of the user, which is what it accepts; Carrier stores it as a wake, never as the person's message, and `session_read` shows it as one.
That turn is a turn like any other: it may create sessions, write to them, stop them and start provider runs.
The four created sessions and four provider runs that may work at a time, and the single wake of each created session, are what bound a chain.

A voice call is not woken by the sessions it creates: it is told of every session's turn ([0114](../adr/sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md)).

A provider run that ends, well or not, wakes its parent the same way and under the same rules, once, and `provider_run_wait` takes the place of `session_wait` ([0101](../adr/sessions/0101-the-end-of-a-provider-run-wakes-its-parent-once.md)).

When there was no wake, because the creator was archived when the session ended or the wake failed, the answer row offers "Read it in this chat": a message of the person that starts a turn with the answer.
Otherwise the row says "This chat is waiting for it" while a `session_wait` or `provider_run_wait` that holds it has not answered and "Read in this chat" once the creator had it, from the wake or from a wait; the notice the host leaves for an end says `waited` when a wait gave the answer, which is how the app tells a chat that read it from one nobody told.
After the person sends it, the row reads "Sent to this chat".

### Permission of a created session

A created session starts at the higher of its creator's permission level and the person's default for new sessions of that account ([0100](../adr/sessions/0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md)).
A default off the scale, such as Claude `bypassPermissions`, has no level to compare, so the creator's level is used, as for a provider run.
A provider run still runs at its parent's level ([0036](../adr/sessions/0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)), and a message one session sends another still runs at the lower of the two ([0090](../adr/sessions/0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md)).

### What the app receives

The summary of a session carries the session that created it, so the header knows which sessions this chat created.
The end of a created session's first task and the end of a provider run each leave an event in the creator or parent with the session, how it ended and the answer, bounded; an approval that starts in either leaves one too, once for each time it starts waiting, not for each approval that waits together.
A wake is an event of its own, which is what the answer row reads to choose its words.
The app and the service ship together and nothing is gated on the hello for this.

## Scope

1. The sessions MCP lists exactly the tools of the table, with the inputs named there, and none of the old names - done when the tool list and a call to each with the new inputs pass - seam: `src/sessions/mcp.test.ts`.
2. An agent waits for sessions with `session_wait`: one to four ids and 1 to 45 seconds, answering when none is working or at the timeout with each state and last message, an unreachable id as not found, a failed preparation as error, and refusing five ids - done when the calls answer so - seam: `createSessions` with `FakeChatRunner` in `src/sessions/sessions.test.ts`, and the tool in `src/sessions/mcp.test.ts`.
3. The instructions of the agents use the new names, say to wait with `session_wait` or `provider_run_wait` and never to `sleep`, and say what a wake is; `session_create` no longer says the agent is not told when it ends - done when `instructions.test.ts` requires them - seam: `src/sessions/instructions.test.ts`.
4. The first task of a created session ending, ok or failed, opens one turn in its idle creator, not before its own agent work ends, and never again for that session: not after a retry, a failed preparation run again or the person's turns - done when each case leaves the creator with one turn - seam: `createSessions` with `FakeChatRunner` and `FakeClock` in `src/sessions/sessions.test.ts`.
5. The wake reaches a creator in each state: closed for idleness (reopened), working or switching (after, several in one turn in order), waiting with `session_wait` (no turn, and a wake again if the wait is cut off before it returned), archived (a notice, no turn) or deleted (nothing), and pending across a restart (delivered) - done when each is observed - seam: `src/sessions/sessions.test.ts`.
6. The wake's input is framed as another session's agent, names the session and how it ended, and holds at most 4000 characters of the answer; it is stored as a wake and `session_read` shows it so - done when the stored event and the text the runner received say so - seam: `src/sessions/sessions.test.ts`, and the text each runner is sent, through `FakeChatRunner`.
7. A woken turn may create, write to and stop sessions and start provider runs - done when each call succeeds in it - seam: `src/sessions/sessions.test.ts`.
8. A created session starts at the higher of its creator's level and the person's default - done when a creator in plan with a default of auto, and one in auto with a default of plan, both create at auto - seam: `src/sessions/sessions.test.ts`.
9. The summary carries the creator, and the creator or parent receives an event for a created session's end, a provider run's end, an approval starting in either, and a wake - done when the app decodes a fixture of each - seam: `src/sessions/server.test.ts`, and a fixture in `macos/Tests/Fixtures` read by `CarrierCoreTests`.
10. A `session_create` or `provider_run_start` call is a static card with the kind, task, where it runs and link, the badge only for another agent, and one card per call - done when canned events (one, several, same agent, other agent, a refusal) choose so - seam: `Delegation.swift`, tested in `macos/Tests/CarrierCoreTests/Chat/DelegationTests.swift`.
11. An answer row appears in the order things happened, "Answered", "Failed" or "Needs you", with "Open session" or "View run" - done when two sessions that answer in reverse order show in that order - seam: `DelegationTests.swift` with canned events, and the [`macos-ui-change`](../../macos/AGENTS.md) procedure with a fixture for each state.
12. "Open session" opens the created session as a normal conversation and "View run" opens the run read-only with a way back - done when the run has no composer and the way back returns to the parent - seam: the `macos-ui-change` procedure.
13. "Read it in this chat" shows only when no wake happened, sends a message of the person with the answer, and the row's other words follow the wake and `session_wait` events - done when canned events give each word - seam: `DelegationTests.swift`, and `src/sessions/sessions.test.ts` for the turn.
14. The header has a provider runs segment and a sessions segment next to Subagents, each with its items' state and links, and none when empty - done when canned events with runs and sessions working and ended fill them - seam: `macos/Tests/CarrierCoreTests/Chat/BackgroundWorkTests.swift` and `SubagentsListTests.swift`, and the `macos-ui-change` procedure.
15. A call that reads several sessions is one tool-group card with a node for each - done when the card has the nodes and the answer follows - seam: `CarrierCoreTests` with canned events, and the `macos-ui-change` procedure.
16. Every new word and code has English and Spanish text - done when `src/sessions/text-codes.test.ts` and the app's string catalog check pass with the new codes - seam: `src/sessions/text-codes.test.ts`, `macos/Tests/Fixtures/text-codes.json`.
17. VoiceOver reads the cards, the answer rows and their buttons by what they do, and announces a new answer row - done when checked in the `macos-ui-change` procedure - no tests: checked by hand with VoiceOver.
18. `docs/ui.md` describes the new pieces, and [sessions-an-agent-can-reach](sessions-an-agent-can-reach.md) says where this spec changed it - no tests: documents.
19. A provider run that ends wakes its parent once, under the rules of stories 4 to 7, with `provider_run_wait` in the place of `session_wait` - done when an idle, a closed, a busy and a waiting parent each get what a creator gets - seam: `createSessions` with `FakeChatRunner` in `src/sessions/sessions.test.ts`.

## Decisions

### Calls made with the owner

- A provider run wakes its parent too, once, under the same rules ([0101](../adr/sessions/0101-the-end-of-a-provider-run-wakes-its-parent-once.md)).
- One wake, and only for the first task. The end of anything after it is the person's business with that session, and the creator is not told again.
- The woken turn has the reach of any turn, as T3 Code does; the limits on what works at once bound a chain ([0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md)).
- A creator closed for being idle is reopened for the wake, or a long task would never wake it.
- A created session starts at the higher of the two levels, with no setting ([0100](../adr/sessions/0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md)).
- A message one session sends another keeps running at the lower of the two levels ([0090](../adr/sessions/0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md)): creating a session is like the person opening one, and writing to one asks for work in that session's context, where a narrow sender must not edit through a broad receiver.
- Tool names: thing then action, `account` instead of agent, `provider_run_*` and not `run_*` (opaque) nor `provider_*` (it would read as listing providers), and the host's tools named now even though they ship in [sessions-across-hosts](sessions-across-hosts.md). No compatibility with the old names.

### Calls made while writing the spec

- The wake is the agent's own turn, like the wake a harness gives for a background task, and Carrier stores it as a wake. It goes through the runner's `send`, as any message does, and the provider records it as a user message, framed, which is what T3 Code does with its delegated completions; no runner gains a method.
- The mark that the creator was told is on the created session's row, because the notice was sent from two places (a failed preparation and the end of the first turn) and could be sent twice.
- A wake pending at a restart is kept and delivered, now that the mark is stored anyway.
- Sessions that end while their creator is busy go into one turn, so a creator of four sessions is not woken four times in a row.
- The answer row "Needs you" comes from an event of its own when an approval starts, since nothing ends then.

### Lost

- One live card that updates as the work runs, the delegation card of today: its answer hides in the scroll and several answers at different times make one moving card.
- A summary card for several delegated together, and a progress-bar or batch view, for the same reason.
- Calling a provider run a subagent or a child session: the first is the provider's and the second is a name of the code.
- Provider runs inside the Subagents segment: they are not the provider's helpers, and both can work in one chat.
- A provider run with no wake, as 0033 had it: an agent that ends its turn without waiting leaves the answer unread.
- The notice only, as 0090 had it, and the button as the only way to read an answer: the agent would poll with `sleep` or stop to ask the person for what it was told to do.
- A woken turn that may not create, write to or stop sessions or start provider runs: it was the first choice, and the owner chose T3 Code's trust.
- A setting for the level of a created session (creator's or the person's default), and the person's default capped at the creator's: the higher of the two was chosen.
- `run_*`, `provider_*`, `agent_list` and the `delegate_*` names.
- The account's name as the badge ("diego"): it reads as a person.
- Coloured left bars and status dots on the cards: they are not the look of the app.

## Out of scope

Anything that crosses a host: [sessions-across-hosts](sessions-across-hosts.md), which also ships `host_list`.
The `@` rules and who may be reached ([0089](../adr/sessions/0089-an-agent-reaches-another-session-only-when-the-person-named-it.md)) do not change.
The card of a subagent and the Subagents list and view stay as they are.
A second wake for what a session does after its first task.
Antigravity, which has no permission levels and cannot be created or driven this way.

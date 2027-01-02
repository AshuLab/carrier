# A sessions service lets you talk to any provider's agent

Status: implemented (v0.1.0)

## Problem

Carrier covers only the automatic half: it takes epics that are ready and implements them. To talk to an agent first (to think, to explore a repo, to write the work down) the person leaves for a terminal or for the provider's own app, so what they ask Claude, Codex or any other agent, and what comes back, lives outside Carrier and outside the app that is about to show their work.

The app is going to have a place for conversations ([0012](../adr/sessions/0012-sessions-and-epics-are-two-separate-worlds.md)), and the macOS epics that build it need something to talk to. Carrier has no part of that today: its only way to run an agent is an unattended execution that takes a prompt in argv, gives no input afterwards and ends in one result for an epic. Nothing in `src/` holds a conversation, and the research behind this ([in-app sessions](../research/in-app-sessions.md)) is the only record of the idea.

This epic is the backend of the conversation and nothing else: a chat with an agent of the person's choice, in a folder, with no screen of its own besides the terminal. It knows nothing about epics, labels or the skills flow; what an agent does with its own tools and skills is the provider's and the person's, as in a terminal.

## Solution

### The host

A sessions service: a process of its own with its own lock, its own control socket and its own SQLite file, all under `<folder>/sessions/`, where `<folder>` is the Carrier folder ([0016](../adr/config/0016-carrier-keeps-everything-in-one-folder-with-a-subfolder-per-process.md)): `state/` (`sessions.sock`, `carrier.lock`, `sessions.db`), `logs/`, `projects/` and `worktrees/`, and its configuration in `sessions.json`. It shares code with the engine (logger and its redaction, process handling) and none of its state, and the engine's stop does not touch it ([0013](../adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md)). A file of its own, with its own Drizzle migrations, keeps two processes from migrating or writing the engine's database; `pnpm db:generate` gains a second config for it and the build copies both migration folders.

A client starts it on demand. `carrier chat` looks for a host on the socket and, finding none, starts `carrier sessions-host` detached, the way `carrier start` starts the engine ([0010](../adr/orchestration/0010-carrier-runs-in-the-background-as-a-detached-process.md)), and waits for the socket to answer. `sessions-host` runs the host in the foreground and is also how it is debugged.
The host starts with only the Carrier folder, `~/.carrier/` or `CARRIER_HOME`: no engine config is needed, and every key of `sessions.json` has a default.
The app starts it when it opens, again when Settings closes and when a session starts, and a client that is attached keeps it alive, so with the app open there is a host to ask, whether or not the engine runs ([ADR 0067](../adr/config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md)).
The host also writes the watched repos, the Behavior values and the roles (`editRole`, `editRepoRole`, `editPersona`, `editFailover`, `setLeadReviewer`, `setOrchestratorProfile`) of `engine.json` (`engineConfig`) and the extra reviewers (`addExtraReviewer`, `removeExtraReviewer`, `setRepoExtraReviewers`, listed as `extraReviewers`): it reads the file as data, so one that is missing, not JSON or invalid is a problem it reports and never a reason to refuse to start, and then asks the engine, if one answers, to reload.
It answers the skills requests too (`skills`, `skillList` and `skillCreate`): a role's own skills in `engine.json`, the list the harness gives for the account the role runs on, and a skill made in the skill home and linked into the harnesses.

A session is live while its agent process runs.
An idle session that no request has named for ten minutes (`idleCloseMinutes` of `sessions.json`: 10, 30 or 60) is closed, whoever is connected: reading its `events`, sending to it or changing its options names it, and listing the sessions does not.
Its process ends, the session stays in the list and resumes by its id.
A client that holds a session open without reading it (the terminal chat at its prompt) asks after it now and then.
A session that is working, or waiting for an approval, is kept live; one with a running subagent is working, even after its turn ended (the SDK runs subagents in the background), and is idle only when its turn is over and every subagent ended, so archive, delete and the idle close treat it as working. `send` is open meanwhile: with only subagents running the turn is closed, and the SDK takes a pushed message as a turn of its own while the background work goes on; `send` is refused (`session.answering`) only while a turn is open or an approval waits.
A background process (a command, a monitor, a dev server) does not make it working: archive and delete stop it first, and only the idle close still spares a session with any background task.
The processes are stopped first and the session is checked again before it closes: a message, a turn, agent work or a switch that came in while they stopped refuses the archive or delete with the usual codes (`session.busy`, `session.tasksRunning`, `session.childTasksRunning`, `session.switching`, `session.resumedMeanwhile`) and the session stays open.
A session resumed after the host restarted has no running subagents.
The host exits one minute after the last live session ended and the last client left, and `carrier chat --stop` closes every session and ends it at once.
Each live session records its process id and its process group; the agent leads its own group, and when a host starts it sweeps the groups a dead host left behind, SIGTERM then SIGKILL, after checking the process is still the recorded command.

### The port and the adapters

The chat runner is the port through which the host drives one provider, with a fake for tests, and it speaks Carrier's own chat events whatever the provider speaks. It is not the `AgentRunner`: nothing in it is epic-shaped, there is no result file and the process is not done after one answer.

Claude's adapter uses the Claude Agent SDK pointed at the user's own `claude` binary; Codex's uses `codex app-server`. ACP is not the seam and no ACP adapter is part of this epic. The first ticket is a spike that settles both paths against the real tools before anything is built on them: input works across several turns; an approval round-trips and a decline is honoured; a session id comes back and a second run resumes it; the options (permission mode, model, reasoning level) can be listed, set and changed; an interrupt stops a turn; the user's installed skills are visible; and the agent's process can lead its own group. The findings are written to `docs/research/chat-spike.md`. If Claude fails the SDK path its adapter falls back to the CLI headless (`claude -p --output-format stream-json`) and then to a terminal pane; if Codex fails, it drops out of the epic, which still closes with Claude.

The session runs as the user: the agent's environment is the host's own, with the user's `CLAUDE_CONFIG_DIR` / `CODEX_HOME` and `gh` login, and no token is minted or injected. The agent names an account of `providers.json` ([0020](../adr/agents/0020-accounts-live-in-a-file-both-processes-read.md)), and the login (`configDir`) and the binary (`command`) are that account's, else the host's own environment and the binary found on the path.

Permissions are the provider's. The adapter lists the provider's own options with their values and the current one, the person picks them per session, and a session the person gave no options starts with the provider's default; Carrier adds no policy and no bypass rule. When the agent asks for approval the host turns it into a chat event with the provider's own choices, keeps it pending while no client is attached, and passes the chosen answer back.

### The record

Sessions and transcripts live in `sessions.db`. A session has an id, the agent's name and harness, the folder, a title (the one its provider gives when it does, else the generator's, else the first line of the first message, cut at 80 characters; the person's Rename is above all, [0069](../adr/agents/0069-a-session-takes-the-title-its-provider-gives-before-the-one-the-text-generator-writes.md)), the options it runs with, the provider's native session id, its state (working, waiting for an approval, or idle), the recorded process, when it was created and last active, and whether it is archived. Chat events are stored in order with an autoincrement id that is the cursor of the `events` request. Each finished turn also has a row with the model, its outcome (ok, interrupted, error), its duration, the number of tool calls and the usage the provider reported, kept as the provider gave it, so statistics can be built later without touching the transcripts.

Text is redacted first and then cut, as in [0006](../adr/orchestration/0006-agent-events-stored-in-sqlite-with-bounded-output.md), but the limits are those of a conversation and not of an epic's log: a message of the person or of the agent keeps up to 64,000 characters, a tool's argument 1,024, and a tool's output the first and last halves of 4,096. A message of the person longer than 64,000 characters is refused when sent, with the reason. A message is stored when it ends; while it is written, its text travels in the `events` reply as `streaming` (see there) and is not stored, so a crash mid-message loses only that message. A session and its transcript go when the person deletes it, or when the session clock does (archived after 15 days and deleted after 30 by default, never with unsaved work; see [the session lifecycle](session-lifecycle.md)).

### The socket

`sessions.sock` is a 0600 Unix socket in a 0700 folder with newline-delimited JSON, a hello on connect and one reply per request, like the engine's, with a strict allowlist of requests. The hello says who answers and which version (`protocol`, `version`) and lists no capabilities: every host runs the same version as the app, so a client asks for what it needs and a host of another protocol or version is refused as one state. Its line cap is 1 MiB, not the engine's 16 KiB, because a pasted spec is a request. The engine's client already connects to a path and reads a hello, so the CLI reuses it.

The app keeps one connection open for what it reads again and again (`list`, `events`, the hello: `SessionsLink`, [the app's reads](../macos/sessions.md#how-the-app-reads-the-sessions-service)) and for the files it uploads, and opens one per request for everything else. That connection counts as a client for as long as the app runs, so the host's exit after the last client is gone waits for the app to quit; it names no session, so it renews no session's idle clock. The sessions' loop reads the archived list every 60 seconds for as long as the app runs, window open or not. The app subscribes on that connection and reads when told, below.

```ts
// requests, all strict objects with a positive integer id
{ cmd: 'agents' }                                          // the configured agents and their binaries
{ cmd: 'list'; archived?: boolean }                        // each row also says `kept` (spared by the lifecycle clock for unsaved work) and `deleteAt` (ms the clock deletes it; null unless archived, with both ages set and not kept), plus `lastMessage` (what the agent last wrote, on one line and cut to 200 characters; null before it answered), `turns` (the turns that finished), `model` (of the last one; null before any) and `lastOutcome` (how the last one ended: `ok`, `interrupted` or `error`; null before any), `background` (what the agent waits for after its turn ended, `[{ id, kind, description, agentWork, startedAt, parentTaskId? }]` with `startedAt` the ms the host first saw each task, `parentTaskId` the `taskId` of the subagent that launched it (the SDK's `parent_task_id`; absent for one the main agent launched, and a client takes an id it knows no subagent by as absent too) and `agentWork` whether the model goes on working while it runs (a subagent, a workflow: true) or it is a background process (a command, a monitor, a dev server: false), as the adapter says it and the host passes it on untouched, empty when nothing: the Claude adapter takes it from the SDK's `background_tasks_changed`, the whole set each time and without the watchers, and sets `agentWork` true only for `task_type` `local_agent`, `local_workflow`, `in_process_teammate` and `remote_agent`, matched exactly, so any other, missing or wrong-typed type is a process ([0056](../adr/sessions/0056-a-session-is-working-only-while-the-model-acts-and-a-background-process-does-not-hold-it.md)); it is kept in memory and not stored, and a process that ends leaves a stored `process` event (below) instead; a session that has some is not closed for being idle; one with agent work cannot be archived or deleted (`session.tasksRunning`, or `session.childTasksRunning` for a child, counting agent work alone), while one with only processes can: the host stops each process through the adapter's `stopTask` before it closes the session, logs one that refuses and goes on, and an adapter with no `stopTask` has nothing to stop), `diff` (`{ added, removed }`: the lines the session changed, counted by git on this Mac from where its worktree was cut (the merge-base of its head with the local or the remote copy of its start branch, whichever is closer to its head, so what landed on `origin` since is not its work) or its folder left the default branch, else from what is committed; null when none or not read yet) and `pr` (`{ repo, number, url, state, checks }`: the pull request of its branch, with `state` one of `open`, `draft`, `merged` or `closed` and `checks` one of `passing`, `failing`, `pending` or null; null while none is known). Neither is read inside the request: `list` answers with what is known and starts a sweep in the background (at most every 15 seconds) that fills them in for the next one
{ cmd: 'open'; agent: string; folder: string; options?: Record<string, string> }
{ cmd: 'resume'; sessionId: string }
{ cmd: 'fork'; sessionId: string; eventId: number }          // a new session cut from the end of that turn (`eventId` is a `turn_end` that `events` marks `forkable`), answered `preparing`; a fork's row and summary carry `forkedFrom` ([spec](session-fork.md))
{ cmd: 'send'; sessionId: string; text: string; command?: string; references?: Reference[]; steer?: true; unheard?: string }   // `unheard` is, in a voice call, the sentence the person talked over ([message context](../message-context.md)); `steer` puts the message into the turn that runs without stopping it, and starts a turn when none does; refused with `session.notSteerable`, and nothing stored, while an approval waits, while the session is being prepared, with a `command`, or when the agent cannot take it; `references` is what the `@` tags of the text stand for, as data beside it (a session `{ kind, token, sessionId }` or an agent `{ kind, token, agent, model?, effort? }`); the host never parses a symbol, it checks each one, stores them with the message and tells the agent the words they stand for ([0089](../adr/sessions/0089-an-agent-reaches-another-session-only-when-the-person-named-it.md)); refused with `session.answering` while a turn is open or an approval waits, not while only subagents run; the first message of a repository waits for the capture of its start point (up to about 30 s on a huge repository) and is refused with `session.answering` while that is taken; `command` is the id of one the session lists; `text` is then what follows its name and may be empty
{ cmd: 'answer'; sessionId: string; approvalId: string; choiceId: string; answers?: Record<string, string> }   // `answers` (question text to answer, a multiple choice's picks joined with a comma, an own answer as typed; at most four) is required to `allow` an approval that has `questions`, and refused on any other approval
{ cmd: 'interrupt'; sessionId: string; keepBackground?: boolean }   // ends the turn that is running; with none running it stops what the agent waits for in the background (a command, a monitor, a subagent), if anything, and with `keepBackground` nothing. Sent with the field to a host whose `offers` say `keepBackground`, without it to one whose `offers` do not, and to one whose `offers` are not held yet with it, then without it if refused (chat-interrupt.json)
{ cmd: 'stopTask'; sessionId: string; taskId: string }       // stops one running subagent or one task the agent waits for in the background (`background[].id` of the session's row), and not the turn; refused for a session that is closed, an adapter without `stopTask` (Codex) and a task that is not running in that session
{ cmd: 'endedWork'; sessionId: string }   // `{ events, cleared }`: the `process` events and the `task` events but `progress` of the whole session, oldest first and shaped as in `events`, so a client that holds only the end of a transcript counts what ended before it; `cleared` is what `clearWork` hid. The `session` of `events` carries `clearedWork`, how many ids that is: a client reads this again when it changes
{ cmd: 'clearWork'; sessionId: string; ids: string[] }   // hides finished subagents (their `callId`) and ended processes (their `taskId`) from the lists of every client; 1 to 2000 ids of up to 200 characters, and the last 2000 are kept; answers `{}`
{ cmd: 'setOption'; sessionId: string; option: string; value: string }
{ cmd: 'agentOptions'; agent: string }   // what an agent offers before a session exists: it is started in a folder of nobody's, read and ended; kept ten minutes, except the local models (`local` on a value of `model`, ADR 0123), asked each time
{ cmd: 'close'; sessionId: string }
{ cmd: 'archive'; sessionId: string; archived: boolean }
{ cmd: 'pin'; sessionId: string; pinned: boolean }              // the person's marks on a session, one set per server, never per device ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)): `list` and the `session` of `events` carry `pinned` (false when unset), `snoozedUntil` and `seenAt` (ms since the epoch; null when unset); each request answers `{}`, is a `sessions` notice like archive and is refused with `session.unknown` for a session that is not there. They work on a child too, which no list shows
{ cmd: 'snooze'; sessionId: string; until: number | null }    // until a time in ms (0 or more), `null` clears it; the service does not wake it, the client reads the time against the host's clock
{ cmd: 'seen'; sessionId: string; at: number }                 // when the person last saw it, in ms (0 or more); the last request wins, even an older time
{ cmd: 'delete'; sessionId: string }
{ cmd: 'events'; sessionId: string; after?: number; before?: number | 'end'; since?: number; until?: number; kinds?: string[]; limit: number; lists?: string; summary?: string; streamed?: { id: number; length: number } }   // limit 1..200; `after` and `before` together are refused (`events.rangeConflict`); `since` (inclusive) and `until` (exclusive) are ms since the epoch; `kinds` is 1..32 kinds the service stores (`user`, `assistant`, `reasoning`, `tool_start`, `tool_end`, `task`, `process`, `approval`, `approval_answered`, `option`, `turn_end`, `compact`, `error`, `notice`, `step`), any other is refused (`events.unknownKind`)
{ cmd: 'endCall'; sessionId: string; seconds: number }   // how long a [voice call](../macos/calls.md) lasted, told by the app when the person hangs up; kept as `callSeconds`
{ cmd: 'tellCall'; sessionId: string; about: string[] }   // gives the agent of a [voice call](../macos/calls.md#news-of-other-sessions) how the last turn of 1 to 4 other sessions ended, or what they wait for, as a turn that is not the person's: `{ told }`, false when they went on or the person stopped them; refused with `session.send.busy` while that agent works
{ cmd: 'sessionRoot'; sessionId: string }   // the folder the file explorer shows ([spec](file-explorer.md)): `{ name, path, branch, git, tracked }`; `branch` is null with no git or a detached HEAD, `tracked` false while the session has no starting state. It reads a live or a closed session, wakes no agent and renews no idle time; refused with `session.preparationUnfinished` before the folder is prepared and `folder.missing` when it is gone
{ cmd: 'sessionFolder'; sessionId: string; path: string; generated?: boolean }   // one folder of it, `path` relative with `/` ('' is the folder itself; at most 4,096 characters, no NUL): `{ entries, truncated, hidden }`, at most 2,000 entries `{ name, kind: 'folder' | 'file' | 'link', size, modifiedAt, executable, ignored, folder? }` (`folder`: a link that leads to a folder inside), folders first; `.git` is never listed, a generated folder git ignores is left out unless `generated` (`hidden` counts them). Refused: an absolute path (`files.absolute`), a `..` segment (`files.climbs`), `.git` in any case (`files.git`), a link that resolves outside the folder or into `.git` (`files.outside`), and `folder.missing`, `folder.notDirectory`, `folder.unreadable`
{ cmd: 'sessionFile'; sessionId: string; path: string; secret?: boolean; attachment?: string }   // a file of it, `path` as `sessionFolder`'s, or, with `attachment` (the id of an upload), a file of a message that was sent, `path` being its name; never a failure for what the file is: `{ state: 'text', text, cut, rev }` (read to 1 MiB, `cut` past it, between characters; `rev` a digest of what was read), `{ state: 'image', mime, data, rev, size }` (the bytes of an image up to 5 MiB in base64, so the reply stays under the 8 MiB of a message) or a state that says why it is not drawn, `{ state: 'secret' | 'app' | 'binary' | 'tooLarge' | 'empty' | 'missing' | 'outside', size? }`. A probable secret by the name asked or the name it resolves to (`.env*`, `*.pem`, `*.key`, `*.p12`, `id_rsa` and the like) sends no content until `secret` is true; an app or an installer (`.app`, `.pkg`, `.dmg`...) is `app`; an image, by its extension (`png`, `jpg`, `gif`, `webp`, `heic`, `tiff`, `bmp`, `ico`, `avif`), is `image` and `tooLarge` over 5 MiB, `empty` with no bytes, and is not checked to be one (the app says it cannot draw what it cannot decode); a script is `text`. No git runs and nothing is converted, so what is read is what is on disk. Refused: as `sessionFolder` for `files.absolute`, `files.climbs` and `files.git`, and `files.unreadable` for a file the process may not read (a link that leaves the folder is the state `outside`, a path that is not there or not a file is `missing`)
{ cmd: 'sessionLinks'; sessionId: string; names: string[] }   // which names of a conversation are a file or a folder of the host, each as the agent wrote it (1 to 200 names of at most 4,096 characters, no NUL): `{ links }`, only the names that are there, in the order asked, each once, `{ name, kind: 'file' | 'folder', inside, path, line? }`. `inside` says the session's folder holds it and `path` is then relative to it with `/` ('' is the folder itself), otherwise `path` is absolute (a name under `~` is the host's home, one that climbs out, a symlink that leads out and anything in `.git` are outside); `line` is the number after a `:` at the end of the name (`a.ts:42`, `a.ts:42:7`, `a.ts:42-50`). It is the one explorer request that takes an absolute name or one under `~` ([0093](../adr/app/0093-the-explorer-reads-through-read-only-requests-of-the-sessions-service-that-name-a-session-and-never-a-path-of-this-mac.md)), and it answers nothing else: for a path outside the folder, only that it exists, what it is and where; no content, no size. No hello capability, as the other explorer requests; refused as `sessionRoot`
{ cmd: 'sessionSearch'; sessionId: string; query: string }   // the files of the session's folder whose name or path the words of `query` match (1 to 256 characters, no NUL; words split at spaces, every one has to match, case and accents ignored): `{ matches, truncated }`, at most 50 `{ path }` (relative to the folder, with `/`), best first: the name equal to a word, then one that starts with it, holds it, a path that holds it, and last its letters in order and close together (from three letters). `truncated`: there are more matches than the answer holds, or the walk stopped after 200,000 files. It looks at what the tree shows, so no `.git`, no generated folder (git ignores it, or, with no git, its name is on the list) and no link followed out of the folder, into `.git` or into a folder; a single ignored file is found. It reads names and never content, so a probable secret (`.env.local`, `id_rsa`) is found by its name like any other file. Walked again on each request, no index. No hello capability, as the other explorer requests; refused as `sessionRoot`, plus `request.invalid` for a `query` that is empty, over 256 characters or holds a NUL
{ cmd: 'sessionChanges'; sessionId: string }              // what differs from the folder before the first message (`sessionRoot`'s `tracked` says whether there is such a state): `{ files, total, truncated }`, at most 2,000 files `{ path, status: 'M' | 'A' | 'U' | 'D', added, removed }` by path, relative to the session's folder (`A` tracked by git, `U` not); a committed change counts, and an ignored file, an untracked one over 10 MB that was there before and a repository inside the folder never do. Refused: `files.notTracked`, `files.changesFailed`, `folder.missing`, `folder.unreadable`
{ cmd: 'sessionPage'; sessionId: string; page: string }   // an HTML page the agent showed, `page` the id of its `page` event: `{ data }`, its bytes in base64, at most 5 MiB ([spec](html-pages.md)). Refused with `session.unknown` or `page.missing`
{ cmd: 'sessionDiff'; sessionId: string; path: string; secret?: boolean }   // how one file differs from the folder before the first message, `path` as `sessionFile`'s: `{ rows, truncated, note }`, the rows of the engine's `fileDiff` (`{ sign: '+' | '-' | ' ' | '@', text }`, an `@` row being git's `@@ -a,b +c,d @@` header, three lines of context), at most 1,000 rows of 2,000 characters and 4 MiB of rows as JSON, `truncated` when it cut. A deleted file is all removed lines and a new one all added; with nothing to draw `rows` is empty and `note` says why: `binary`, `too-big` (a diff of over 20,000 lines, or a new file over 1 MiB), `no-changes` (a file that is as it was, a folder, an ignored file, a file that is not there) or `secret`: a probable secret, by the name asked or the name it resolves to, sends nothing until `secret` is true, and git does not run before that. No filter, hook, textconv or external diff of the repository runs. Refused: as `sessionFile` for its path (`files.absolute`, `files.climbs`, `files.git`, and `files.outside` for a link that leaves the folder, a deleted file under one too), `files.notTracked`, `files.diffFailed`, `folder.missing`, `folder.unreadable`
{ cmd: 'providers' }                                       // the accounts of providers.json with their state, their editor fields and who uses each, `fileExists`, the harnesses found with no account and the local servers; `problem` and no accounts when the file does not match
{ cmd: 'getEngineConfig' }                                 // engine.json as the engine loads it: `{ rev, exists, config }`
{ cmd: 'listForgeAgents' }                                 // the Agent Forge bots of the host: `{ agents, registry }`
{ cmd: 'getEngineSetup' }                                  // what Fleet's setup asks of the host: `{ login?, forge: { installed, registry, agents } }`
{ cmd: 'createEngineConfig'; author: Role; reviewer: Role; leadReviewer?: Role; repos: string[] } // makes engine.json once (`Role` is `{ identity: { kind: 'gh' } | { kind: 'forge'; agent }, provider: account }`, repos at most 500): `{ saved, engine, reason? }`
{ cmd: 'listDoctorChecks' }                                // removed 2026-12
{ cmd: 'beginAttachment'; name: string; size: number }      // starts keeping a file for the next message: `{ attachment }`, an id the host makes (see Attachments)
{ cmd: 'putAttachmentChunk'; attachment: string; offset: number; data: string } // the next bytes of it, base64, at most 32 KiB of bytes: `{ received }`
{ cmd: 'finishAttachment'; attachment: string }            // the file is whole: `{ path }` on the host, which the message names
{ cmd: 'discardAttachment'; attachment: string }           // takes a file away: an open upload only from the connection that began it, a whole one from any; `{}`, and no error for one that is gone
{ cmd: 'stop' }                                            // the host: close every session and exit
```

The `events` reply carries the events after the cursor, the new cursor, the session's summary (the base fields of a row of `list`, `summary(row)`, plus `live`, `turn` (true while a turn is open, whoever opened it; false when the session is not live; with `state` working and `turn` false only subagents run, and `send` is open) and `background` as the row has them (`turn` is also on a row of `list`), so a client that reads a session's events needs no list to know whether it runs; a host that predates them leaves them out; a session that was archived and then resumed says `archived` and `live` both, and a client that wants what the list said takes it as not live and with no background tasks), the message being written (`streaming`), the pending approvals, the options with their values and the commands the session lists. A `reasoning` event, the text of one finished thinking block of the agent, is sent only to a request that sets `reasoning: true`, and only a host whose hello lists `reasoning` understands that; any other request keeps getting the events it knew.
With `before` the reply is the `limit` events immediately before that id, or the newest `limit` for `before: 'end'`, oldest first, so a client reads the end of a transcript without reading all of it ([0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)).
An event the service still holds back (a `turn_end` waiting for its `forkable` mark) is never in such a reply, nor any event after it.
The `cursor` of such a reply is the id of the newest event of that page, or `after` (else 0) when the page is empty, and it is not a point the client has caught up to: for `before: 'end'` it is the newest event the service answers, so the client goes on with `after` from it, but for `before: N` it is below `N` and events between it and the end of the transcript are still unread, so a client that reads back keeps the cursor it already has.
In a read with `after` and none of `kinds`, `since` or `until`, when no event is newer than `after`, the `cursor` is the newest event this read could answer if that is below `after`, so a client that holds more than the database has (one restored from a backup, with the same `dbId`) can tell, as long as it compares the `cursor` with the one it holds.
`since` and `until` keep the events by the time the service stored them (not the provider's), `kinds` only those kinds (`reasoning` still only for a request that sets `reasoning: true`), and the filters combine with each other and with `after`, `before` and `limit` by AND.
A page is also cut when the data of its events, as JSON, passes about 1 MiB, always keeping at least one event: reading forward it keeps the oldest and the cursor is the last one answered, reading with `before` it keeps the newest and `more` says there are older ones, so a client continues from the cursor, or from the first event it holds when reading back, and loses none; a page can then hold fewer than `limit` events with more to read.
The reader the sessions MCP shares (`storedEvents`) takes `since` and `until` the same way.
Every reply says `more`, true when the session has events older than the first one answered (counting the kinds the request would have been answered with: `reasoning` only when asked, never the inherited ones of a fork), and `dbId`, the id of the `sessions.db` that answered.
`dbId` is random, written by the migration that creates the `database_identity` table (so a database from before it gets one at its first start) and the same for as long as the file lives; a client that keeps events compares it.
The reply also carries `listsRev`, the host's name for the current options and commands.
A client that sends it back as `lists`, and only to a host whose hello lists `listsRev`, gets `listsUnchanged: true` and no `options` or `commands` while they are the same: they are most of the reply's bytes and almost never change, and a poll asks every 250 ms.
A client that sends no `lists` gets both every time, as before.

The reply sends only what the client does not have of the rest.
The message being written is `streaming: { id, from, text }`: `id` names the message (it is new for each message, and the host's clock seeds it, so a message of a host that started again is never taken for one held before), `text` is the message from its character `from`, and a message that is not being written has an empty `text`.
A client says what it holds as `streamed: { id, length }` (the length in UTF-16 units, as the host counts them); the host answers `from` equal to that `length`, and the characters after it, only when `streamed.id` is the message being written and `length` does not pass its current length.
In every other case (no `streamed`, another message, a longer length) `from` is 0 and `text` is the whole message so far.
A client appends `text` when `from` is the length it holds and replaces its text when `from` is 0.
The summary is left out (`session` is absent) while the client sends back as `summary` the `summaryRev` of its last reply, the host's name for the current summary; a client that sends none gets it every time.
The terminal client polls `events` by cursor every 200 ms; the app subscribes and is told when to read, below.

#### Change notices

[0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md): the service says that something changed and the client pulls the state with `list` and `events`; a notice carries no data.

```ts
{ cmd: 'subscribe'; sessions?: boolean; sessionIds?: string[]; fileSessionIds?: string[] }   // at least one field; each list: at most 50, each a session id
// reply data
{ rev: number; cursors: { [sessionId: string]: number } }
// notices: one line each, with no `id`, like the hello
{ event: 'changed'; topic: 'sessions'; rev: number }
{ event: 'changed'; topic: 'session'; sessionId: string; cursor: number }
{ event: 'changed'; topic: 'files'; sessionId: string }
```

`fileSessionIds` is for the file explorer ([spec](file-explorer.md#following-changes)): while a connection names a session there, the service watches the session's folder (a recursive watch, in `src/sessions/file-watch.ts`) and says `files` when something under it changed, with no other data.
What happens under `.git` or under a folder named like a generated one (`GENERATED_FOLDERS` of `explorer.ts`) says nothing.
A notice goes out at once and then at most one each 500 ms, and a turn that ends says one too (`changes.filesChanged`); the client then reads again what it shows (`sessionRoot`, `sessionFolder`, `sessionFile`, `sessionChanges`).
The folder is watched once however many connections name it, and no longer once the last one leaves or a `subscribe` that does not name it replaces its set.
It is not `sessionIds`: it keeps no session awake, answers no cursor, starts no agent and does not renew a session's idle time.
A session that is gone or not prepared, or a folder that cannot be watched, is not refused: it says nothing but the end of a turn.
No hello capability names it: a host that does not know the field refuses the `subscribe` as `request.invalid`, and the app subscribes to files only after a host answered `sessionRoot`.

#### Attachments

A client that is not on the host's machine cannot put a file in the host's `sessions/pending` folder, so it sends the file over the connection: `beginAttachment` with the name and the size, `putAttachmentChunk` for each part in order, `finishAttachment` for the path, and `discardAttachment` to take it back.
The host (`src/sessions/attachment-uploads.ts`) answers these four from the connection itself, not from `ChatControls`, because an upload belongs to the connection that began it.
This Mac's own app uses them too: there is no other way in.

The id is `randomUUID()`, the same shape as a session's.
The file is written in `sessions/pending/<id>.part/<name>` while it is not whole, and `finishAttachment` renames the folder to `sessions/pending/<id>` and answers `{ path: '<carrier>/sessions/pending/<id>/<name>' }`, which is the layout `claimAttachments` takes: the app puts that path in the block "Attached files:" after the message, and the host moves the copy into the session when the message is sent.
An unfinished `.part` is no id `claimAttachments` takes, and the day sweep of pending removes it like any other entry.

The host checks, as an allowlist, and refuses in words with a code (the English words are the fallback, the code is what a client decides by):

- `attachment.nameInvalid`: the name is not a plain name, that is empty or blank, `.` or `..`, over 255 bytes, or holds `/`, `\`, NUL or another control character (a newline would break the list of files).
  Any other Unicode name goes.
- `attachment.tooBig` (`megabytes`): the size is over 25 MiB, the limit of the app.
- `attachment.tooMany` (`count`): the connection has four uploads open.
- `attachment.noRoom`: `sessions/pending` holds 1 GiB, counting what is open at its whole size.
- `attachment.outOfOrder` (`expected`): the offset is not what was written, so there is no hole and no overwrite.
- `attachment.overrun`: the chunk goes past the size said.
- `attachment.incomplete` (`received`, `size`): `finishAttachment` before every byte arrived.
- `attachment.unknown`: no upload open with that id on this connection (a second `finishAttachment`, an upload the connection lost, an id of another connection).
- `attachment.writeFailed`: the disk would not take it; the upload is dropped and the failure is logged.

A request line is at most 1 MiB on the Unix socket but a frame of the remote connection holds 64 KiB, so a chunk is at most 32 KiB of bytes (43,692 characters of base64), about 43 KiB with the rest of the request.
The chunks go one at a time and each waits for its reply; the reply to `putAttachmentChunk` says how many bytes the host has, which is the client's progress.
A connection that closes takes its unfinished uploads with it at once; a whole one stays until its message is sent, a `discardAttachment` or the day.
`discardAttachment` takes only an id, never a path, and removes `pending/<id>` (a symlink named like an id is removed as the link).
Folders are not uploaded.
Once its message is sent a file is in the session, `sessions/data/<session>/attachments/<id>/<name>`, and a client that cannot read the host's disk asks for it with `sessionFile`, `attachment` and its name; no hello capability names it, so a host that does not know the field refuses it as `request.invalid`.
The golden `attachment-upload.json` has one upload with its replies and two refusals, and is read by the app's tests.

### Offers

What a host offers is its own, and the client asks it, never a file of the machine it runs on ([ADR 0079](../adr/server/0079-a-host-says-its-own-models-and-accounts.md)).
`offers` launches no agent and runs no probe.

```ts
{ cmd: 'offers' }
// reply data
{ rev: string; scratch?: true /* the host has scratch sessions (ADR 0105); a host before them leaves it out */; keepBackground?: true /* its `interrupt` takes `keepBackground`; an older host refuses the field and leaves this out */; steer?: true /* its `send` takes `steer`; an older host refuses the field and leaves this out */; allowedHosts?: true /* it takes the allowed hosts' requests; a host that leaves it out is asked none of them */;  createSession?: true /* it takes `createSession` from another host; one that leaves it out takes no session */; agents: ChatAgent[] /* as `agents` */; accounts: { name: string; harness: string; found: boolean /* the host found its program */; displayName?: string; label?: string; icon?: string; color?: string }[] }
{ cmd: 'subscribe'; offers?: boolean; ... }                       // off when left out, like the other fields; alone it is enough
{ event: 'changed'; topic: 'offers'; rev: string }                // no data: a client that holds `rev` reads nothing
```

`rev` is 16 hex characters of a sha256 of the chat agents (and whether each binary is found), the accounts of `providers.json` whole with whether each binary is found, that the host has scratch sessions, mid-turn steering, allowed hosts and takes sessions from another host and, when the file is wrong, its errors.
A host that gains scratch sessions with an update says another revision, so a client that kept its offers asks again; a client reads a host whose offers have no `scratch` as having none.
It is a digest of content, so it survives a restart of the host when nothing changed.
The notice is sent after `setAccounts`, `addAccount`, `editAccount`, `removeAccount` and `setTextGenerator` write the file, coalesced like the other notices; a hand edit is found by the client's safety read.
A host whose `providers.json` is invalid refuses `offers` as it refuses `agents`.
The golden is `apple/Tests/Fixtures/chat-offers.json`.

### Allowed hosts

The other hosts this server may use for its agents, each because the person allowed it ([ADR 0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).
A client asks them only of a host whose `offers` say `allowedHosts`.

```ts
{ cmd: 'allowedHosts' }
{ cmd: 'allowHost'; name: string; address: string /* ws://host:port or wss://host */; serverId: string /* the other server's `GET /info` */; token?: string }
{ cmd: 'removeAllowedHost'; serverId: string }
// reply data of the three: the list as it is after the request, never a token
{ hosts: { serverId: string; name: string; address: string; hasToken: boolean }[] }
```

`allowHost` connects to the address before it keeps anything, and a second time with the same `serverId` replaces the name, address and token.
A refusal keeps nothing and says which it was: `host.itself`, `host.otherServer` (the address answers as another server), `host.unreachable`, `host.token`, `host.blocked`, `host.unanswered` (the other host's Tailscale did not answer), `host.down` (no sessions service there) and `host.incompatible` (another protocol version).
`removeAllowedHost` of a host that is not listed changes nothing.
The hosts and their tokens are in `<folder>/sessions/state/allowed-hosts.json`, readable by the user only and written through a temporary file.
A file that cannot be read or is not that shape refuses the three with `host.listUnreadable`: it is left as it is and never read as empty.
Inside the service, `createAllowedHosts` (`allowed-hosts.ts`) also gives `read()`, the hosts with their tokens, and `onChange`.
The golden is `apple/Tests/Fixtures/chat-allowed-hosts.json`.

#### Asking an allowed host

The sessions MCP's `host_list`, and `account_list` and `project_list` with a `host`, ask the other host its `offers`, `agentOptions` and `listProjects` (`other-hosts.ts`).
Each call opens a connection, checks the server id, and closes it when the answer is in.
A host has 10 s to connect and answer, and `host_list` asks them all at once.
With models, each account's probe has its own connection and 30 s, all at once, because a host answers one connection's requests one at a time.
While the list cannot be read, this host still answers, `host_list` says so in `problem`, and naming another is refused with `host.listUnavailable`, without the file's path.
Every reply is checked against the shape the tool reads, and no answer holds an address or a token.
`host` is a name or a server id: this host's own answers as when it is left out, a name two hosts share is refused with their ids (`host.ambiguous`, `host.ambiguousWithOwn`), and one that is not allowed with `host.notAllowed`.
`session_list` takes this host only; `session_create` takes an allowed one.
`host_list` says `notOffered` on an account whose harness has no permission levels, which takes no work from another session.

#### A session created from another host

A host takes this request when its `offers` say `createSession` ([ADR 0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).

```ts
{ cmd: 'createSession'; task: string; account: string; model?: string; effort?: string; project?: string /* a name or a folder of `listProjects` */; repository?: string /* `owner/name` */; origin: { serverId: string; sessionId: string }; requestId: string }
// reply data
{ sessionId: string; title: string }
```

The host applies its own rules.
`project` is one of its registered projects.
With no `project`, it is the registered one whose `origin` is `repository`, when exactly one is; none, several or no `repository` create nothing and list the projects.
The creator's server sends `repository` only with no `project`: the GitHub `owner/name` of the session's `origin` (of its base folder for a worktree), and nothing for a scratch session or any other address.
In a git repository the session works in a new worktree cut from the default branch.
It starts with what the person set there, as a new session of the app does: a project whose defaults name an agent gives its access to any account, over the one of `newSession` of `sessions.json`, and its model and effort only to that agent; without them `newSession` does the same.
With no access set in either it starts free, as every new session does ([ADR 0122](../adr/sessions/0122-every-chat-has-one-access-scale-and-a-new-session-starts-free.md)); an access that account does not list becomes `default`, which asks, and never free.
The same `origin` and `requestId` answer the same session.
A refusal creates nothing and says what the host has instead (`session.fromHost.*`, `agent.*`, `project.*`).
The session keeps where it came from, `list` says it as `origin`, and its first turn is not the person's, so its agent creates and drives nothing from it.

The creator's server keeps a row for each session it created elsewhere (`created_elsewhere`), which counts towards the four at once.
A creator at its limit asks the hosts which of those sessions still work.
`session_read`, `session_send`, `session_stop` and `session_wait` refuse one with `session.elsewhere`.
A request cut before its reply is sent once more with the same `requestId`, and a later call that repeats that `requestId` is not refused at the limit, unless the service restarted meanwhile.
`two-hosts.test.ts` runs the second service in a process of its own (`other-host.fixture.ts`), since a service takes its folder from `CARRIER_HOME`.

#### The answer from another host

The host of the created session keeps how its first task ended on the session's row; the creator's server asks for it and wakes the creator, so the host never calls back.
A first task that is cut, by that service stopping or crashing or by the person closing the session, ends as `failed`: it is kept at the close, or by the next start after a crash, and a later turn does not change it.

```ts
{ cmd: 'firstTasks'; sessionIds: string[] /* 1 to 1000 */ }
// reply data: the ones that another host's session created here; one that was deleted is left out
{ sessions: { sessionId: string; title: string; working: boolean; ended?: { outcome: 'ok' | 'failed'; answer: string /* cut at 4000 characters */ }; asks?: { id: number /* the same while the same wait lasts */; text: string } }[] }
```

While a row is still to be told (`created_elsewhere.creatorTold`), the creator's server keeps one connection to its host, subscribed to `sessions`, and reads `firstTasks` when it connects and at each notice, at most once a second (`watch-elsewhere.ts`).
With `wake: false` there is no such wait, so unlike on one host the creator also gets no "Needs you" row.
It closes the connection when nothing is pending there, and a pending answer keeps the service from ending when idle.
A host that fails, a refused token included, is tried again after 1 s, doubling up to 60 s, and the pauses start again only after a connection that held for 60 s; a new token or address the person gives is tried at once.
A session the host no longer has, and a host this server may no longer use, end the wait, and the creator is woken with the reason in the place of an answer.
The wake is stored on the row (`creatorWake`) in the transaction that marks it told, and delivered as on the same host ([sessions between sessions](sessions-between-sessions.md#the-creator-hears-once)).
What the creator's transcript keeps of such a session (`wake`, `handback`, the end notices and `from`) says which host it is on (`serverId`, and `host`, its name, where there is one); an event without `serverId` is of this host.
A creator's summary lists, in `createdElsewhere`, the sessions on other hosts whose first task has not ended (`serverId`, `host`, `sessionId`, `title`, `awaited`: whether the creator will be told), and it is sent again when that list changes.
The reply is another host's input: its shape and sizes are checked, and the answer goes between the `<answer>` tags.

### Projects notices

The host says when its projects change, as it says its offers ([ADR 0081](../adr/server/0081-a-host-says-when-its-projects-change.md)).

```ts
{ cmd: 'listProjects' }                                         // reply data: { rev: string; projects: ... }, as before plus `rev`
{ cmd: 'subscribe'; projects?: boolean; ... }                   // off when left out, like the other fields; alone it is enough
// reply data of a subscribe that names the projects: { rev; cursors; projectsRev: string }  the revision `listProjects` answers now
{ event: 'changed'; topic: 'projects'; rev: string }            // no data: a client that holds `rev` reads nothing
```

`rev` is 16 hex characters of a sha256 of the entries of `projects.json` as the file has them and whether each folder is there and is a git repository (`src/sessions/projects-rev.ts`; the `origin` that `listProjects` reads with git is not in it); when the file is wrong, of its errors.
It is a digest of content, so it survives a restart when nothing changed.
The notice is sent after every write of the file by the service (`addProject`, `removeProject`, `updateProject`, `moveProject`, `updateProjectIcon`, `setProjectIconImage`, `updateProjectDefaults`, `updateProjectTags`, `updateProjectActions`, a project the service adds when a session starts in a folder that is not listed, a clone or `newProject` that ends, `deleteProjectFolder`), coalesced like the other notices, and only to a connection that was last told another revision.
A hand edit says nothing: the client's safety read finds it.

#### Models of a harness for a role

A role names an Antigravity model by its full id, with the level in it (`gemini-4-argon-low`), while `agentOptions` lists the family and the level apart; the host runs its own CLI and says the full ids ([ADR 0079](../adr/server/0079-a-host-says-its-own-models-and-accounts.md), amended by [ADR 0084](../adr/server/0084-the-models-of-antigravity-that-a-role-names-come-from-the-host-even-now-that-the-chat-serves-antigravity.md)).

```ts
{ cmd: 'harnessModels'; harness: 'agy' }      // any other harness is `request.invalid`: a chat lists its models through `agentOptions`
// reply data
{ harness: 'agy'; models: { id: string; label: string }[] }   // the lines `agy models` prints as `id<TAB>label`, in its order
// refusals (codes, each with { harness })
'models.noAccount' | 'models.failed' | 'models.timedOut'
```

It runs `models` of the first `agy` account of `providers.json` whose program the host found (the account's `command`, else the `agy` of its `PATH`), with the host's environment, no shell and no stdin, in a process group of its own, for 20 s at most (`src/sessions/harness-models.ts`).
A CLI that hangs is killed with its children and the request refused at once; a failure is not kept.
The answer is kept for the revision of the offers it was asked under and ten minutes at most, so an edit of an account is never answered with the models before it.
The golden is `macos/Tests/Fixtures/chat-harness-models.json`.

- `subscribe` replaces the whole set of the connection (what is left out is off), so it is idempotent and the client sends it again whenever what it shows changes; `{ sessions: false, sessionIds: [] }` unsubscribes everything. An id of a session that does not exist is left out of `cursors` and is not an error.
- `rev` is the list's revision: a counter of the service, from 0 at start, that increases at each change of what `list` shows (a session made, deleted, archived or restored, renamed or retitled, its state, its `children` and their `needsPerson`, its live and background marks, its last activity, its pull request and its lines). `cursors` has the latest event cursor of each subscribed session that exists (the number `events` answers as `cursor`, with every kind of event counted).
- A `sessions` notice goes to a connection that subscribed to the list. A `session` notice goes only to the connections subscribed to that session, when it has a new event, its state or its summary changes (a child's state too), an approval is asked or answered or its streaming text moves. So a `session` notice can repeat a cursor: read `events` on every notice, do not compare cursors. A session that was deleted says nothing of its own; the list's notice says it.
- Coalescing, for each connection and topic (and each session id): the first notice goes out at once, then at most one per 100 ms, and a change that comes inside the window is followed by one notice at its end, so the last change is always followed by a notice. A hundred changes in a moment are two notices.
- A notice is delivered at most once: the client reads in full when it connects or reconnects and keeps a slow safety read.
- A session that a connection is subscribed to is not closed for being idle while it is (it counts as named); it starts the idle time again when the last subscription to it ends, by `subscribe` or by the connection closing.
- Notices go the same through the remote gateway: one line is one frame, and a notice is under 200 bytes. The change hub that says it is `changes.ts`; the writers call it after a write.
- Not noticed: `deleteAt` and `kept` of a row, which move with the clock and `sessions.json` and are read with the list.

The folder of `open` must be an absolute path to an existing directory and is resolved to its real path. It is refused when it lies inside `<folder>/engine/` or is reached through a symlink into it: a session never works in the engine's shared clone or in an epic's worktree. A reply that fails names the reason in words and never the provider's or the system's own message when that could carry more than the client should see.


### Engine config notices

The host says when `engine.json` changes, as it says its projects ([ADR 0097](../adr/server/0097-a-host-says-when-its-engine-config-changes-and-the-app-reads-the-settings-when-it-opens.md)).

```ts
{ cmd: 'getEngineConfig' }                                      // reply data: { rev: string; exists: boolean; config: ... }, as before
{ cmd: 'subscribe'; engineConfig?: boolean; ... }               // off when left out, like the other fields; alone it is enough
// reply data of a subscribe that names the engine config: { rev; cursors; engineConfigRev: string }  the revision `getEngineConfig` answers now
{ event: 'changed'; topic: 'engineConfig'; rev: string }        // no data: a client that holds `rev` reads nothing
```

`rev` is a digest of what `getEngineConfig` says (`src/sessions/engine-config-rev.ts`); when the engine would not load the file, of what is wrong with it.
Every request that writes `engine.json` tells the hub after the write, and so does a write of `providers.json` or `projects.json` (the config is checked against them); a hand edit says nothing and is found by the client's safety read.
The hub keeps, for each connection, the revision it last told it and sends a notice only when the revision is another one; notices coalesce like the others.

### The client and the config

`carrier chat` is a thin client of that socket, in plain lines and without a full-screen UI. `carrier chat --workspace <folder> [--agent <name>]` opens a conversation and prints the reply as it streams; an approval is asked at the prompt with the provider's choices; `/options` lists the options, `/option <id> <value>` changes one, `/quit` leaves and the session stays. Ctrl+C during a turn interrupts it, at the prompt it leaves. `carrier chat --resume <id>` resumes a session and prints its end of the transcript (its last 20 events, one `events` request with `before: 'end'`), `--list` lists the sessions (folder, agent, state, age), `--list --archived` lists the archived ones, `--archive <id>`, `--unarchive <id>` and `--delete <id>` do what they say, and `--stop` stops the host.

The chat's configuration is a level of its own, `<folder>/sessions.json` ([0016](../adr/config/0016-carrier-keeps-everything-in-one-folder-with-a-subfolder-per-process.md)). Every key is optional and so is the file, and the schema is strict: an unknown key is an error.

- `agents`: the agents a session can start with. Without it there is one per account of `providers.json` (`claude`, `codex` and `agy` by default), each on the account of the same name, with the provider's defaults. A name is a lowercase word (letters, digits and hyphens, starting with a letter), `account` names a Claude, Codex or Antigravity account of `providers.json`, and `model` and default `options` are optional. An option the adapter does not list is refused when the session opens.
- `projectsFolder`: where the chat brings projects onto the Mac, an absolute path or one starting with `~/`; `<folder>/projects` by default. It is read again at each request, so a change applies to the next clone.
- `githubCallTimeoutSeconds`: a positive integer, 30 by default.
- `logLevel`: `info` by default.

The agents, the timeout and the log level are read when the host starts. A file that cannot be read or does not match the schema makes the host refuse to start and name the key; it does not run on defaults the person did not choose. The engine's config has no section for it.

### Refusals and config requests in the code

`ChatRefused(code, words, params)` (`runner.ts`) is every refusal of the host: the code is a string literal that matches `textCode` (`/^[a-z][a-zA-Z]*(\.[a-z][a-zA-Z]*)+$/`, `<area>.<what>`), each param is a string or a number, and `pnpm typecheck` refuses one without a code ([ADR 0055](../adr/design/0055-a-refusal-carries-a-code-and-its-parameters-and-its-english-words-are-the-fallback.md)).
The reply of the socket is `{ id, ok: false, error, code, params }`, today's shape with `code` and `params` beside `error`, so an app that predates the codes reads it as before; the codes are listed with an example of their params in `macos/Tests/Fixtures/text-codes.json` (`UPDATE_FIXTURES=1 pnpm test` rewrites it, `text-codes.test.ts` checks it against the sources).
A helper that computes a reason elsewhere returns a `Reason` (`code`, `words`, `params`) and its caller throws `refusedFor(reason)`.
The other texts the host sends keep their words and gain a sibling `code` and `params`: a notice (`text`), a preparation step (`detail`), a clone's `error`, a cleanup's `skipped.reason` and a provider's `problem`.
A step that fails on a `ChatRefused` keeps its code and params.
They are stored with the event, and an event stored before them reads back with its words and neither.
The scanner of `text-codes.test.ts` finds each by the literal `code: '<code>'` beside a literal `params: { ... }`.
The hello lists `config` when the host answers the requests that change the files it owns ([ADR 0053](../adr/config/0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md)); a client sends them only when it is there and runs `carrier config` otherwise ([cli](../cli.md#carrier-config)).
Each reads the raw file again, applies the change, validates the whole result with the file's strict schema and renames a temporary file over it; a value the schema refuses is `config.problem` with the key path and the kind of problem, and the file is left as it was.
`project-edits.ts` (`projectEdits`, written through `updateProjectsFile`; a project that is not there is `project.missing`) holds the nine of `projects.json` and the projects folder of `sessions.json`:
`addProject { folder }`, `removeProject { path }`, `updateProject { path, name?, pinned?, hidden? }`, `moveProject { path, folder }`, `updateProjectIcon { path, changes }`, `setProjectIconImage { path, mime, data }`, `updateProjectDefaults { path, changes }`, `updateProjectTags { path, add, remove }`, `updateProjectActions { path, actions }` and `setProjectsFolder { folder }`.
An icon image is a PNG or JPEG of at most 32 KiB (the remote gateway's frame is 64 KiB, base64 included), checked by its bytes and kept as `<folder>/sessions/project-icons/<uuid>.png|jpg`, mode 0600; the entry names it in `icon.image`, `setProjectIconImage` clears the icon's color and mark, and a file no entry names any more is deleted with the write that dropped it.
`getProjectIconImage { path }` (`projectIcons`) answers `{ image: { mime, data } | null }`.
`project-delete.ts` and `deleteProjectFolder { path }` (`sessions.ts`, behind `deleteProjectFolder`): only a project of origin `cloned` or `created`, whose folder is a real directory (not a link) inside the projects folder, is deleted; the root, the home folder or one that holds it, the projects folder and a folder that holds another project are refused first, each with its own code.
A main clone or worktree with uncommitted changes or unpushed commits, or a worktree whose session is open, stops it with `{ deleted: false, blockers }` and nothing changes; otherwise the session worktrees outside the folder are removed, the folder is deleted, the entry leaves `projects.json` and the reply is `{ deleted: true, path, removedWorktrees, leftWorktrees }`.
`editSessionsSettings { changes }` (`editSessionsSettings` of `config.ts`) changes `archiveAfterDays`, `deleteAfterDays`, `scratchArchiveAfterDays`, `scratchDeleteAfterDays`, `callDeleteAfterDays`, `worktreeStart`, `idleCloseMinutes`, `newSession` and `instructions` (2,000 characters at most) of `sessions.json`, and `null` removes a key; `newSession` is replaced whole and every field of it is checked.
`getSessionsSettings` (`getSessionsSettings` of `config.ts`, golden `chat-sessions-settings.json`) answers `{ settings: { archiveAfterDays, deleteAfterDays, scratchArchiveAfterDays, scratchDeleteAfterDays, callDeleteAfterDays, worktreeStart, idleCloseMinutes, newSession, instructions } }` as the host reads the file (a wrong value is the built-in default), and refuses `config.problem` when the file is not valid at all.
`getEngineConfig` (`readEngineConfig` of `config/engine-read.ts`, golden `engine-get-config.json`) answers `{ rev, exists, config }`: `engine.json` as the engine loads it (its schema over the defaults, with `providers.json` and `projects.json`), without `providers`.
With no file it is `exists: false` and the built-in defaults; a file the engine would not load, that is not JSON or an object, or is over 1 MiB, is refused `config.problem` with its `path` and `problem`, and nothing is given a default.
`listForgeAgents` (golden `engine-list-forge-agents.json`) answers `{ agents: { name, label?, appId? }[], registry: 'found' | 'none' | 'unreadable' }`, the bots of the host's Agent Forge registry, by an allowlist of those three fields.
`getEngineSetup` (`engineRequests` of `engine-requests.ts`, golden `engine-get-setup.json`) answers `{ login?, forge: { installed, registry, agents } }`: the `gh` login (`ghLogin`, left out when `gh` is missing or signed out), whether `agent-forge` is installed, and what `listForgeAgents` says.
The accounts are `providers`, the projects `listProjects` and whether `engine.json` is there `getEngineConfig`: the setup reads them there.
`createEngineConfig` (`engineCreateRequest` of `config/engine-create.ts` and `createEngineConfig` of `config/engine-edit.ts`, goldens `engine-create-config.json` and `engine-create-config-lead.json`) makes `engine.json` when there is none (ADR 0088) and answers `{ saved, engine, reason? }` like the other writes (`engine` is `notRunning` with no engine).
Each role gets the model and effort its account starts on (`startingModel` of `harnesses/starting-model.ts`, shared with `carrier init`); the Orchestrator signs as the Author; the file is checked whole, repos included, and linked into place so a file that is there is never replaced.
It is refused with `config.problem` and `path`/`problem` `(file)`/`alreadySetUp`, `repos[n]`/`notAProject` (or `notARepo`, `alreadyWatched`, `sameFolderName`), `agents.<role>.provider`/`invalid` (not an account of `providers.json`), `agents.<role>.model`/`empty` (no model to start from, e.g. a local server that is not running) or `(providers.json)`/`invalid`, and nothing is written.
A host that predates it refuses both requests with `request.invalid`.
`listDoctorChecks` (removed 2026-12; it was in `doctor-requests.ts`, golden `chat-doctor-checks.json`) answered `{ checks }` as `carrier doctor --json` prints them, from the same `runDoctor`; it is refused `doctor.notSetUp`, `doctor.configInvalid` or `doctor.timedOut` (120 seconds), and requests that come together share one run.
`providers` answers for each account the editor's fields (`model`, `provider`, `autoCompact`, `launchArgs`, `idleCompaction`) and `uses` (who names it, in words), and `fileExists` ([shapes](server-front-door.md#what-is-done), 24).
A session started with no `agent` (`open`, or a plan) takes the `newSession` defaults (`startingWith` in `sessions.ts`): the agent the file names when it is listed and found, else the first found, and its model, reasoning and access only when that agent offers them; with no agent at all it refuses `agent.none`.
`providers-requests.ts` and `engine-reload.ts` hold the five of `providers.json`: `setAccounts { accounts }`, `addAccount { account }`, `editAccount { name, changes }`, `removeAccount { name }` (refused while a role, a repo override, a failover list or a chat agent names the account) and `setTextGenerator { choice }`.
`config/providers-edit.ts` writes the file, then `reloadEngine` asks the engine to read it, and the reply is `{ saved, engine }` with `engine` `applied`, `refused` (with `engineReason`) or `notRunning`; `fake-engine.ts` is the engine socket the tests ask.
When no host answers, `carrier config` runs the same functions in its own process.
Every request has a golden request and reply, `macos/Tests/Fixtures/chat-*.json`, listed in `config-requests.json` (`src/sessions/config-requests.test.ts` fails for a request without a golden).
`disk.ts`: `listProjectDisk` answers at once what `project_sizes` of `sessions.db` holds (main clone and `worktrees/` together; nulls if never measured) and `measuring`. `refresh: 'stale'` queues those never measured or a day old, `now` all; the measure (`du -sk`, faked in tests) runs in the background, a failure is logged and keeps the last figure.
`browse.ts` holds three read-only requests that let a front-end ask the host about its disk instead of reading its own (the app may be on another machine than its server):
`hostInfo` answers `{ home, projectsFolder, carrierFolder, hostname, serverId }`: the home of the user the host runs as, the projects folder as clones and new projects use it (`sessions.json`, `~` expanded, absolute), the Carrier folder, `os.hostname()` and the id in `server.id` (the one `GET /info` says; null while `carrier server` never ran in that folder, and nothing is created to say it).
A client that holds two hosts with the same `serverId` knows they are one server.
`listProjects` answers `{ projects }`: each entry of `projects.json` as the file has it (hidden ones too, a file that does not match is `config.problem`), plus `status` (`ok`, or `notFound` when the folder is not there), `isGit` (the folder has a `.git`) and `repo`, the `owner/name` of a GitHub `origin` (`resolveOrigin`, so an ssh alias of GitHub counts, as in `workspace`; null for no origin or another host), all read at each request and never stored.
`listDirectory { path }` (1 to 4096 characters, absolute or `~`) answers `{ path, parent, entries, truncated }`: `path` resolved, `parent` null at the root, and the folders in it, sorted by name without regard to case, symlinks to folders followed, each as `{ name, path, git, hidden }` (`git`: it has a `.git`; `hidden`: its name starts with a dot), at most 2000 (`truncated`).
It is refused with `folder.notAbsolute`, `folder.missing`, `folder.notDirectory` or `folder.unreadable`.

### The code behind the requests

What `src/sessions/AGENTS.md` leaves out: how the requests in `sessions.ts` and `projects.ts` behave where the code is not obvious from its names.

#### Preparation and actions

`openPlan` turns a plan (a folder, a repository to clone or a new project, with a branch or a worktree) into a `preparing` session.
Its steps (`clone`, `fetch`, `worktree`, `checkout`, `action`) run in the background and are stored as `step` events ([0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md); `startFrom`, `worktreeStart` and the fetch before the cut: [session worktrees](session-worktrees.md)).
A project's actions are read from `projects.json` at each preparation: `afterClone` after the `clone` step, `newWorktree` after `worktree` or `checkout` and before the agent ([projects](projects.md)).
`restore` (`folderOf`) runs the `newWorktree` actions when a cleaned folder comes back, one restore per session (`restoring`: cleanup, delete and archive refuse it, and `summary` says `running`).
A stop or `cancelPreparation` aborts the running action; a restore keeps its folder and the next open goes on from that action.
`retryPreparation` repeats a failed preparation from where it stopped, and `cancelPreparation` deletes the session and answers the plan.
`regenerateTitle` rewrites one title with the text generator, `regenerateTitles` queues the ones that still have a first line, and `autoTitle` titles a session after its first ok reply ([0038](../adr/agents/0038-a-text-generator-is-declared-in-providers-json-and-the-chat-host-writes-session-titles-with-it.md)).

#### Children and switching

A child session (`parentSessionId`, `startChild` of `delegate_start`, [0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)) is a session of its own agent in its parent's folder, with its options lowered to the parent's level.
Its row is inserted first, with no `await` before, so it holds one of the parent's four slots and its `delegationRequestId` (never in a summary) while it opens, and the row goes if the open fails.
The list leaves children out, and a parent's summary has `children` (each with its `title`, its task's first line, and the `lastOutcome` of its last turn); a session another one created says which in `createdBySessionId`.
`refuseChild` refuses `send`, `resume`, `archive`, `delete`, `rename`, `regenerateTitle`, `setOption`, `fork` and a switch on a child; `interrupt`, `close`, `answer` and `events` work as usual.
A child opens with `child: true` (its approvals offer Allow and Deny only) and its MCP token never gets `act`.
`switchAgent` ([0032](../adr/sessions/0032-a-session-changes-agent-by-starting-a-new-conversation-and-the-new-agent-reads-the-old-one-through-the-chat-mcp.md)) moves an idle session to another agent: the new conversation opens with the handoff as its `instructions` and the old one closes after that, so a refusal leaves the session as it was.
The session is in `switching` meanwhile, which every request and a second switch check, and the old conversation is detached.
The notice has `switched: { from, to }`, and later opens and resumes pass the handoff again.

#### Adapters and the MCP

Codex's `usageLimitExceeded` is not retried: it is an `error` with `reason: 'usage_limit'` before `turn_end`, and `resetsAt` is from `account/rateLimits/read`, else `resetText`.
The sessions MCP ([0024](../adr/sessions/0024-the-chat-mcp-lives-in-the-chat-host-and-is-injected-per-session.md), [spec](sessions-mcp-engine.md)) keeps a hashed bearer token per live conversation in `McpSessionRegistry`, revoked by `invocationId` when the conversation ends.
Every tool is handed to the adapters by name (`tools` of `ChatRunner.open`) and runs unasked (Claude: `allowedTools`, and `canUseTool` in `plan`).
`delegate_wait` uses `waitChildren`, and `history` also reads `related` sessions.

#### Projects requests

`projects.ts` brings projects onto the Mac with the person's `gh` login ([0015](../adr/projects/0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md)), under the projects folder.
`cloneRepo` shares one clone between its waiters, stops it when nobody waits and passes progress lines on, one a second; the clone step of a plan runs it and it is no request of its own.
The other reads are `githubRepos` and `repoBranches`.
A preparation that succeeded registers its folder in `projects.json` if a project can be there (`register`, `checkProjectFolder`, else a notice), except a scratch session's, which makes `<Carrier folder>/sessions/scratch/<its id>` first (empty, no git, no step of its own), and a [voice call](../macos/calls.md)'s, `<Carrier folder>/sessions/calls/<its id>` in the same way; neither is ever registered ([0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)); `bring` fetches a repository that is a project already, and the origin is `created`, `cloned` or `added` ([0063](../adr/projects/0063-every-folder-a-person-uses-is-a-project-and-a-repository-is-one-project.md)).
`cloneProject` clones in the background into `<parent or projects folder>/<owner>/<name>`, answers at once and registers it; for a repository that is a project already (`projectOfRepository`) it answers `alreadyProject` with its folder.
`newProject` makes `<parent or projects folder>/local/<name>` with `git init -b main` and origin `created`.
Both refuse a taken name, a parent inside Carrier's folders and a mismatched `projects.json`.
`listProjectClones` lists the clones running and failed (kept until `dismissClone`); a running clone holds the idle exit and a stop aborts it.
`listProjectWorktrees { folders }` takes up to 100 folders at once and answers one `{ folder, worktrees }` or `{ folder, error }` each, joining `sessions.db`.
It gives a project's main clone and worktrees with branch, session, age, `activity`, `integration` and `pullRequest` behind `worktreeIntegration` ([worktree state](worktree-state-in-projects.md)), and the main clone keeps a `state` for the Trash.
It and `cleanProjectWorktrees` first refresh the open pull requests (`data.refresh`).
`cleanProjectWorktrees { folder }` removes the worktrees that are Merged or In main, have a session and have nothing open (`carrier config`; the branch stays).
The Projects page asks `listProjectRefs { folder, scope?, query?, limit? }` (what the repository holds, listed by a handful of git commands), `checkProjectRefs { folder, ids, refetch? }` (what removing each would lose, and its verdict), `findFinishedRefs { folder, scope? }` (what Clean up takes) and `removeProjectRefs { folder, items }`, where each item names what the person saw (its commit and the losses accepted), so anything that changed since is refused (`project-refs.ts`).

### What was cut

The chat inside the engine process, for tying conversations to the engine's stop and lock. Reading the providers' own history instead of keeping a transcript, because the list, the search and the statistics would depend on files that differ and change. ACP as the seam, because v2 is alpha and its Claude and Codex agents sit on the same SDK and app-server. A Carrier policy for permissions or for `gh pr merge`, because the provider's own system decides what the agent may do and what the person approves. An on/off switch for the terms question, because this is for personal use and nothing is published. A push channel, because polling by cursor is what the engine's socket already does and the terminal client does not need less than 200 ms (change notices were added later for the app, [0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md); the data still travels only in replies). Clone, new repository and scratch folders as workspaces, because the picker that chooses them is the next epic's. A watcher process that kills the agents when the host dies, in favour of the sweep at the next start.

## Scope

1. From a terminal, `carrier chat --workspace <folder> --agent claude` opens a conversation with the agent in that folder, starting the host if it is not running, and the reply is printed as it streams.
2. Over several turns the agent remembers the conversation.
3. When the agent asks for approval, the terminal shows the question with the provider's own choices and the answer is honoured, including a decline; if the person leaves while it is pending, it stays pending and can be answered after `--resume`.
4. The person can list the session's options (permission mode, model, reasoning level, whatever the provider offers), change one while the session runs, and a value the provider does not list is refused.
5. Ctrl+C during a turn interrupts it and the session stays open for the next message.
6. A closed session, also after the host ended or died, resumes by its id with the same agent context, and the transcript so far is shown. When the provider has lost its own copy of the conversation, the session still wakes: a new conversation starts in the same folder and the transcript says, in a `notice`, that the agent does not remember it.
7. `--list` shows the sessions with their folder, agent, state and age; a session can be archived, unarchived and deleted from the terminal (`--archive`, `--unarchive`, `--delete`), and a deleted one leaves nothing behind.
8. The same conversation works with Codex through the same port, or the epic closes without Codex if its spike failed.
9. A folder that does not exist, is not a directory, or is inside the engine's folder is refused with a reason.
10. The host starts with the first chat, closes an idle session that no request named for ten minutes by default (`idleCloseMinutes`), exits one minute after the last live session and client are gone, and `--stop` ends it at once; stopping or restarting the engine changes none of this.
11. Every message, tool call and approval is stored in the transcript redacted and bounded, and each turn records its model, outcome, duration, tool calls and usage.
12. After a host crash, the next host start ends the agent processes the dead one left and marks those sessions closed and resumable.
13. A developer can test the host, the socket and the client with a fake runner and a temporary SQLite, with no provider installed.
14. The configured agents can be listed, and `sessions.json` validates and is documented in `docs/configuration.md`.

## Decisions

Implementation calls follow the Solution above and [0013](../adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md); this is the shape the chat runner has to take, trimmed to the decision. The spike may add to it what the providers force, not remove from it.

```ts
type ChatOption = { id: string; label: string; values: { id: string; label: string; detail?: string; version?: string }[]; current: string };
// What the person can invoke from the message box, whatever the provider calls it. The client lists these and sends one by `id`; how each
// provider is told is the adapter's: Claude reads `/name arguments` in the message, Codex takes a skill item before the text.
type ChatCommand = { id: string; name: string; description: string; argumentHint?: string; kind: 'skill' | 'command' };
type ChatChoice = { id: string; label: string; allow: boolean };
type ChatUsage = Record<string, number>; // as the provider reports it

type ChatQuestion = { question: string; header: string; options: { label: string; description: string; preview?: string }[]; multiSelect: boolean };

type ChatEvent =
  | { kind: 'user'; text: string; steered?: true }           // `steered` when it went into a turn that was open: it does not begin one
  | { kind: 'assistant' | 'reasoning'; text: string; parentCallId?: string }  // a finished message or thinking block; `parentCallId` is the call that launched the subagent it was made in, absent for the main agent's
  | { kind: 'delta'; text: string }                           // streaming, never stored
  | { kind: 'tool_start' | 'tool_end'; callId: string; tool: string; arg?: string; output?: string[]; status?: 'ok' | 'err'; parentCallId?: string }
  | { kind: 'task'; callId: string; taskId: string; state: 'started' | 'progress' | 'completed' | 'failed' | 'stopped'; agentType?: string; text?: string; lastTool?: string; tools?: number; tokens?: number; ms?: number; background?: boolean; parentCallId?: string }  // a subagent's life, joined to its launching call by `callId`
  | { kind: 'process'; taskId: string; state: 'completed' | 'failed' | 'stopped'; taskType: string; text: string; parentTaskId?: string; ms: number }  // a background process (not agent work) that ended, stored once at its end, so it stays visible after it leaves `background`: `taskType` the SDK's `task_type`, `text` its command or description (redacted, cut), `parentTaskId` the subagent that launched it, `ms` how long it ran (the SDK's `duration_ms`, else what the adapter measured); the event's own `at` is when it ended. No exit code: the SDK sends none, `failed` is all it says. It moves no state and wakes no turn, so a process still never holds `working`
  | { kind: 'approval'; approvalId: string; tool: string; arg?: string; choices: ChatChoice[]; questions?: ChatQuestion[] }  // `questions` when the agent asks the person (Claude's AskUserQuestion): no `arg`, choices `allow` (send the answers) and `deny` (skip)
  | { kind: 'approval_answered'; approvalId: string; choiceId: string; answers?: Record<string, string> }
  | { kind: 'option'; id: string; value: string }
  | { kind: 'turn_start' }                                   // a turn the provider opened itself (a background subagent ended; the Codex adapter opens it when a subagent or a background command ends, which Codex does not do); the host's own, never stored
  | { kind: 'turn_end'; outcome: 'ok' | 'interrupted' | 'error'; model?: string; usage?: ChatUsage; providerTurnId?: string }
  | { kind: 'compact'; trigger?: 'manual' | 'auto'; before?: number; after?: number; ms?: number; error?: string }  // the provider summarized the conversation to free context (the person's `/compact` or its own auto-compact): the context in tokens before and after; `error` instead when it failed and the context is as it was
  | { kind: 'error'; text: string }
  | { kind: 'notice'; text: string; lostNativeId?: string };  // said by the host, never by an adapter: a plain line, not a failure

interface ChatConversation {
  readonly options: ChatOption[];
  readonly commands: ChatCommand[];            // skills and commands to invoke; empty when the provider has none or does not say
  /** The provider's id for this conversation, once it has one. */
  readonly nativeId: string | undefined;
  /** Set when a resume found nothing to resume and the provider began a new conversation instead. */
  readonly startedOver?: boolean;
  send(text: string, command?: ChatCommand): void;
  steer?(text: string): Promise<void>;         // a message into the running turn; absent when the provider cannot, rejects with `session.notSteerable` when this turn cannot
  answer(approvalId: string, choiceId: string, answers?: Record<string, string>): void;
  interrupt(): Promise<void>;
  stopTask?(taskId: string): Promise<void>;   // Claude's is `Query.stopTask`, Codex's is `turn/interrupt` of the subagent's thread or `thread/backgroundTerminals/terminate`
  setOption(id: string, value: string): Promise<void>;
  close(): Promise<void>;
  onEvent(listener: (event: ChatEvent) => void): void;
}

interface ChatRunner {
  open(args: { folder: string; resume?: string; options?: Record<string, string>; env: NodeJS.ProcessEnv }): Promise<ChatConversation>;
}
```

The runner's `open` rejects when the provider is not installed or not logged in, and the host turns each into a reason a client can show. A native id the provider does not know is not one of them for Claude: its adapter starts a new conversation (`startedOver`), and the host stores a `notice` with the lost id, drops the id from the session and carries on; a provider without that fallback rejects, as the others do. Adapters keep their own typed parsing and never throw on a line they do not know. The host treats an agent process that ends on its own as the end of the turn if one was running (outcome error) and of the live session otherwise.

The sessions socket's request union is its own and strict, in the style of the engine's, with the same hello (`protocol: 2`, which rose with this wire, [0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)). The cursor polling choice was a reversible default, which is why it had no ADR; the notices on top of it are [0076](../adr/server/0076-the-sessions-service-pushes-change-notices-and-the-client-pulls-the-state.md).

A session's pull request is looked for once, by its branch, with the person's own `gh` login ([ADR 0015](../adr/projects/0015-the-chat-brings-projects-onto-the-mac-with-the-persons-own-github-login.md)), and stored on the session (`prRepo`, `prNumber`, `prUrl`, `prState`, `prChecks`, `prCheckedAt`).
After that only its state is asked again, by number and in one GraphQL request for all the open ones, at most once a minute.
A merged or closed one is final, and gives way only to a newer open one on the same branch.
A merged or closed pull request counts for the session only when it closed at or after the session was created: an older branch of the same name had it. An open one links whenever it was opened. A link already stored is not looked at again.
The lines changed come from `git diff --numstat`, read-only and with the repository's own diff and text filters off.
A sweep reads them again after a minute, and looks again after three for the pull request of a session that has none.
An idle session (and its children, which work in its folder) whose `lastActiveAt` has not moved since they were read waits ten minutes for the first and thirty for the second, since nothing the agent did can have changed them; one that works or waits for an answer (a long silent tool sends no event) keeps the minute and the three.
A change made by hand in an idle session shows up to ten minutes late, and a pull request opened by hand up to thirty (a turn that ends looks at once).
A row's `lastMessage` is cut from the start of the message: a list reads at most the first 2,000 characters of it, and the whole message when that holds a quoted `NAME="..."` assignment, which `redact` hides only when it sees the closing quote.
Without `gh`, a network or an origin on GitHub, a row simply has no pull request.

Testing seams, by story:

- Stories 2, 3, 5, 6, 7, 9, 10, 11, 13: the host through the same interface its socket uses, a request in and a reply out, with a fake chat runner (it plays scripted events, holds approvals and ends on cue) and a temporary SQLite, and an injected clock for the minute rules. This is the broadest seam and carries most of the behaviour. The socket gets its own test in the style of the engine's server test: strict objects, an unknown command, the line cap, the 0600 mode.
- Stories 1 and 4 at the terminal: the `chat` command with scripted input and output streams against an in-process host over a real temporary socket with the fake runner.
- Stories 1, 3, 4, 5, 6, 8 per provider: each adapter replayed against a recording of that provider's real conversation, with only the transport faked, as the harness adapters are tested against their fixtures; the recordings are made by the spike. A gated integration test per provider runs the real tool (`CARRIER_IT_*`, listed in its header) and covers what the recordings cannot: resume, interrupt and the skills.
- Story 9: the folder check as a pure function over real temporary folders, including a symlink into the engine's folder.
- Story 12: the sweep with the process table and the kill injected.
- Story 14: the sessions config's load test (default agents, unknown harness, bad name, unknown field, a missing file).
- No tests: the spike's findings document.

## Out of scope

The macOS conversation view, the sessions list, archive and search as screens, the workspace picker and the Home page: epics 3 and 4. A link between a session and anything on GitHub, and everything of the solve flow (labels, tickets, who applies `solve:epic:ready`). More providers than Claude and Codex, ACP, images and attachments, checkpoints and revert, forks and switching provider mid-session, plan or subagent views, Take over, mobile and remote, and a web UI. Clone, new repository and scratch folders as workspaces. An automatic cleanup of transcripts and any statistics screen or query beyond what is stored. A `doctor` check for the chat agents' binaries, and making a host started by the app find the user's tools when the app has a minimal `PATH`: that belongs to the epic that starts it from the app. Publishing: the written answer from Anthropic on using a Claude subscription from an app that starts the user's own `claude` is needed before any build with sessions is published, and is not part of building this.

## Open questions

Whether the Claude Agent SDK, used as the research describes it, gives what the spike asks: a permission callback, interrupt, a way to change the model, a way to point it at the user's own binary and to start the process as the leader of its own group, and whether its npm package brings a binary of its own. Settled by the spike against the SDK's reference and a real run.

Whether the user's installed skills (`/sharpen` and the rest) are visible to a session through the SDK and through the Codex app-server. Settled by the spike.

How steady the Codex app-server is for a long conversation, and how it lists the options of a session. Settled by the spike; the epic closes with Claude alone if it fails.

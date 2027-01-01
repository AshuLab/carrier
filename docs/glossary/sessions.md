# Sessions

**Session** - The conversation an agent holds in its harness, identified by an id the harness can resume (`claude --resume`, `codex resume`, `agy --conversation`). Each execution has one; the app shows an execution's work as one session block and Continue in Terminal resumes it ([0007](../adr/app/0007-continue-in-terminal-through-a-validated-descriptor.md)).
_Avoid_: execution (the invocation with its time limit and result), thread, chat.

**Sessions service** - The process that holds user sessions: it starts when a person opens the first chat and ends when no session is running and no client is attached.
It has its own lock and control socket, shares code with the engine but not its state, and the engine's stop does not touch it ([0013](../adr/sessions/0013-the-chat-host-is-its-own-process-with-an-adapter-per-provider.md)).
The app starts it when it opens, and it is also the config owner of every file of the Carrier folder (`engine.json` included) ([0067](../adr/config/0067-the-chat-host-owns-every-config-file-and-the-engine-only-reads-engine-json.md)).
It is the service of the server that a front-end sees as `/sessions`, and its process (`carrier-sessions-host` under Node, `carrier sessions-host` under the Bun executable), its folder (`<folder>/sessions/`), its file (`sessions.json`) and its CLI command (`carrier sessions-host`) carry the same name ([0070](../adr/server/0070-the-chat-host-is-the-sessions-service-and-everything-is-renamed-at-once-with-no-compatibility.md)).
_Avoid_: chat host, chat server, session manager, engine (the engine runs epics).

**Chat runner** - The port through which the sessions service drives one provider's agent: open or resume a conversation in a folder, send a message, answer an approval, interrupt, set an option, close. One adapter per provider implements it (Claude, Codex) and a fake stands in for tests. It is not the `AgentRunner`, which runs one unattended execution to a result.
_Avoid_: provider client, driver.

**Chat event** - What a chat runner reports about a conversation in Carrier's own shape, whatever the provider speaks: a message from the person or the agent, a tool call and its outcome, an approval asked, an option changed, the usage of a turn, the end of a turn. The host stores them as the transcript of a user session, bounded and redacted.
_Avoid_: agent event (the epic executions' events), message, log line.

**User session** - A conversation the person starts inside the app with the agent of their choice, in a workspace. It belongs to no epic ([0012](../adr/sessions/0012-sessions-and-epics-are-two-separate-worlds.md)), is disposable once its job is done, and can be archived. It is a Session in the sense above, when that conversation is not an epic's execution.
_Avoid_: chat, thread.

**New session draft** - What the app shows in New session before the first message: a plan (a folder, a repository to clone or a new project; the branch, worktree and its name; the agent and its options; the text and attachments).
Choosing or changing any of it does nothing on the machine ([0018](../adr/sessions/0018-a-new-session-is-a-plan-and-the-host-prepares-it-when-the-first-message-is-sent.md)).
When the person leaves New session with text or attachments unsent, the host keeps it as a named draft in the sidebar's Drafts group so it can be resumed or discarded from any device ([0110](../adr/sessions/0110-session-and-new-session-drafts-are-kept-by-the-server.md)).
The plan's workspace is one of four kinds: a `folder` that exists, a `repo` to clone or fetch, a new project (`newProject` in Swift and `newProjectKind` in TypeScript, `project` on the wire), an empty folder the host makes with `git init`, or `scratch` (`scratchKind`), which names no folder and takes no branch and no worktree: the host makes its folder when the message is sent.
_Avoid_: new chat, new session (the session does not exist yet), form, wizard.

**Session draft** - Unsent text, references or attachments left in an existing user session's message box, kept on that session's host ([0110](../adr/sessions/0110-session-and-new-session-drafts-are-kept-by-the-server.md)).
It appears in the sidebar only while that session is not focused, and is cleared when sent, discarded or when the session is archived or deleted.
_Avoid_: reply draft, unsent buffer, saved prompt (that is `PromptDrafts`, reusable snippets).

**Preparation** - What the sessions service does after the first message is sent, in the background and in order, only the steps the plan needs: `clone` (or `fetch`) or `project`, `worktree` or `checkout`, the project's `actions`, `agent`, `message`. The session is `preparing` and the conversation shows it as a group of its log under the first message, with a row for each step as it starts; the group folds when the agent answers and stays as "Prepared the session" ([0098](../adr/app/0098-the-preparation-of-a-session-is-a-group-of-the-conversations-log-under-the-first-message-and-stays-after-the-agent-answers.md)); a failed step stops it and opens its row with the reason in words, and Try again repeats what did not finish, while Cancel stops the running step and deletes the session (a finished clone stays in the projects folder). A repository to watch is added to the engine's `repos` only after the agent has answered.
_Avoid_: setup (that is a repository's own scripts, out of scope), provisioning, bootstrap.

**Session lifecycle** - The life of a user session: created by its first message, worked in, then archived or deleted by the person or by the clock. A session idle for 15 days is archived and an archived one idle for 30 days is deleted, both from its last activity and both configurable in `sessions.json`; a delete by the clock spares a session with unsaved work ([0019](../adr/sessions/0019-sessions-age-by-the-clock-and-an-automatic-delete-never-removes-unsaved-work.md)).
_Avoid_: expiry, retention, auto-clean.

**Sessions MCP** - The MCP server the sessions service runs for the agents of its sessions, named `carrier-sessions` in the harness: loopback only, on by default, injected into one session when it opens and never into the agents of an epic or the user's own CLI configuration ([0024](../adr/sessions/0024-the-chat-mcp-lives-in-the-chat-host-and-is-injected-per-session.md)). Its tools are pre-approved in the harness; what each may do is its access level.
_Avoid_: Carrier MCP (the engine has none), orchestrator MCP, the app's MCP.

**Toolkit** - A group of tools of the sessions MCP kept together, with their schemas, handlers and tests, and added as one. The first is `capabilities`; each later capability is a toolkit of its own.
_Avoid_: plugin, module, skill (a skill is the person's or a plugin's).

**Tool access level** - What a tool of the sessions MCP declares when it is defined: it reads, it reads as a session (it needs to know which session is calling) or it acts as a session (it changes something and needs a live session that holds the capability to act). The server checks it before the handler runs, and a tool that declares none does not register.
_Avoid_: permission (that is the harness's own, asked of the person), scope, role.

**MCP token** - The random secret that identifies one session to the sessions MCP and carries its capabilities. It is kept hashed and only in memory, and ends when the session closes or sits idle.
_Avoid_: session id (that is the session's own), API key, login.

**Agent switch** - A person changing the agent of a user session between turns: the session keeps its transcript, folder and worktree and goes on in a new native conversation with another configured agent, of another harness or another account of the same one ([0032](../adr/sessions/0032-a-session-changes-agent-by-starting-a-new-conversation-and-the-new-agent-reads-the-old-one-through-the-chat-mcp.md)). Changing only the model of the same agent is an option change and not a switch.
_Avoid_: failover (Carrier moving an epic's role by itself when credits run out), provider switch, migration.

**Handoff** - What the new agent of a switched session receives with its first message: a bounded selection of the stored transcript (the person's first message and the newest ones, up to 16,000 bytes), the ids of what was left out and the pointer to the sessions MCP's `session_read` tool that reads them. Carrier chooses it and no agent writes it, and it carries no reasoning, tool state or attachments.
_Avoid_: summary, compaction, context transfer.

**Subagent** - An agent the harness of the session's own provider runs inside an execution, with no session of its own and no card of its own: the app counts it in the Subagents segment of the window header and opens it from there. It is the provider's feature, and Carrier only shows it.
_Avoid_: child session, delegate, provider run (those are sessions of another agent that Carrier starts).

**Provider run** - One task that a session hands to an account through the sessions MCP's `provider_run_start`: a real session with its own agent and transcript, working in the parent's folder at the parent's permission level, on the parent's host, kept out of the list of sessions and listed in its parent's summary.
It runs one task and takes no message from the person, who can open it read-only from a link in the parent and answer its approvals ([0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md)).
It ends with its parent.
The code and the older decisions call it a child session, and the tools were `delegate_*`.
_Avoid_: child session (the name in code), subagent (that is the provider's own), delegate, sub-session, worker, thread.

**Created session** - A user session that an agent starts with the sessions MCP's `session_create`: it has no parent, is in the list under its host like any other, runs on the account and model the creator picks, and the person can go on with it once it is idle.
It opens in the creator's repository, or in the registered project the creator names with `project` ([0104](../adr/sessions/0104-an-agent-names-the-project-of-a-session-it-creates-from-the-registered-projects-only.md)).
It starts at the higher of its creator's permission level and the person's default ([0100](../adr/sessions/0100-a-created-session-starts-at-the-higher-of-its-creators-level-and-the-persons-default.md)).
When its first task ends it wakes its creator once.
After that it is only a session.
_Avoid_: child session, delegated session, sub-session.

**Creator wake-up** - The one turn the sessions service opens in a session when a session it created ends its first task, or a provider run it started ends ([0101](../adr/sessions/0101-the-end-of-a-provider-run-wakes-its-parent-once.md)), with that session's answer as input, framed as another agent's words and not the person's ([0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md)).
It reopens a creator closed for being idle, waits for one that is working, and is a turn like any other in what it may do.
_Avoid_: notification, callback, ping (it starts a turn; the notice alone did not).

**Delegation** - The person asking, in a session, for work to go to other agents, which the agent carries out with the sessions MCP's `provider_run_start`, in any mode and with no approval of its own ([0036](../adr/sessions/0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).
It starts provider runs and moves nothing out of the parent. Creating a session is not a delegation: the new session answers to nobody.
_Avoid_: failover, subagent call, handover (the parent keeps the session).

**Message context** - What Carrier adds to a message before its agent gets it, in `<carrier-context>` blocks the chat does not show: the device it came from, or that another agent wrote it ([0129](../adr/sessions/0129-carrier-says-what-it-adds-to-a-message-in-one-tag.md), [every case](../message-context.md)).
_Avoid_: frame, prefix, note, system message.

**Session reference** - The `@` tag in a message of the person that names another session. It holds that session's id, shows its current title, and is what lets the agent read and drive it ([0089](../adr/sessions/0089-an-agent-reaches-another-session-only-when-the-person-named-it.md)).
_Avoid_: mention, link.

**Permission level** - Carrier's scale for what a chat session may do without asking, from reading only to `free`, the same option (`permissionMode`, "Access" in the app) on every harness ([0122](../adr/sessions/0122-every-chat-has-one-access-scale-and-a-new-session-starts-free.md)).
Levels 0 to 4 are the steps plan, asks, edits, the agent decides and free.
It exists to keep a provider run from having more privilege than its parent ([0033](../adr/sessions/0033-an-agent-delegates-to-another-agent-through-child-sessions-and-every-delegation-asks-the-person.md), [0036](../adr/sessions/0036-a-session-delegates-in-every-mode-and-a-child-runs-at-its-parents-permission-level.md)).
_Avoid_: permission mode (Claude's own option), sandbox (Codex's own option), access level (what a sessions MCP tool declares, [0024](../adr/sessions/0024-the-chat-mcp-lives-in-the-chat-host-and-is-injected-per-session.md)).

**Turn** - The stretch of a session in which the model acts: from a message of the person (or a wake-up by the agent's own work) to the end the agent reports.
A session is working only during a turn or while it has agent work; what is left running after the turn ended is not the model working.
_Avoid_: run, job, activity (anything that is not the model acting).

**Steer** - Sending a message into an active turn so the agent incorporates it without cancelling the work already in flight.
Unlike queueing (which holds the message until the turn ends) and interrupting (which stops the turn before starting a new one), steering keeps the running turn open and ends with a single turn completion.
_Avoid_: mid-turn interrupt, inject, nudge, redirect (in code and English copy; Spanish copy uses "Redirigir").

**Background task** - Anything the agent started that is still running after its turn ended, as the host lists it in a session's `background`: an agent work or a background process.
_Avoid_: job, pending task.

**Agent work** - A background task that is the model's own work: a subagent or a workflow.
It will wake the agent with a result, so the session is still working while it runs.
_Avoid_: background job, async task.

**Background process** - A background task that is not the model working: a command, a monitor, an MCP tool, a dev server left running.
The turn is over, the session is done and the process is a fact about it, not work (it does not mean the engine's [Detached run](orchestration.md)).
_Avoid_: job, service, daemon, running task.

**Fork** - A new user session that starts from a point of another: the end of one of its turns.
It has the conversation up to that turn and, when the folder is a git repository, a session worktree holding the files as the turn left them; in a folder that is not a repository it has the conversation alone, in the same folder.
It is a session of its own, listed and archived like any other, and the source is not changed ([0082](../adr/sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md)).
_Avoid_: branch (that is git's), copy, duplicate, provider run (that is a delegation's), rewind (the source does not go back), checkpoint.

**Turn snapshot** - The state of a session's folder when a turn ends, kept in a hidden git ref of its repository: the commit `HEAD` pointed at and everything the turn left in the tree, uncommitted and untracked files included, ignored ones not.
It is what a fork's worktree is made from, it is taken only for an `ok` turn in a git repository, and it goes with the session ([0082](../adr/sessions/0082-a-fork-starts-from-the-end-of-a-turn-and-brings-the-files-of-that-turn-from-a-snapshot-kept-in-git.md)).
_Avoid_: checkpoint, backup, stash.

**Tail** - The newest chat events of a session: what a client asks for first when it opens one, and what it reads from its cache before it asks the sessions service for anything.
Older events are read from the cache or from the service only when the person scrolls up to them ([0095](../adr/sessions/0095-the-sessions-service-answers-any-stretch-of-a-transcript-and-says-which-database-it-is.md)).
_Avoid_: last page, latest messages, head (the oldest end).

**Session cache** - What the app keeps on disk of a session's chat events, as the sessions service sent them, so that opening the session draws from the Mac and asks the service only for what came after.
It is the app's and nothing else reads it, it holds one unbroken stretch of the transcript, it goes with the session, and it can be deleted at any time because the service still has everything ([0094](../adr/sessions/0094-the-app-keeps-each-sessions-events-on-disk-as-the-service-sent-them-and-the-service-stays-the-authority.md)).
_Avoid_: transcript copy, offline store, history database.

**Session marks** - What the person marks on a session: pinned, snoozed until a time, and what of it was seen (a turn not seen yet reads "Done"). The sessions service keeps them with the session, one set per server, and every front-end reads and writes them there ([0103](../adr/sessions/0103-pins-snoozes-and-what-was-seen-are-kept-by-the-server.md)).
_Avoid_: preferences (they are not the app's), flags, labels (those are GitHub's).

**Scratch session** - A user session that works in a folder of its own, made for it and never a project: the host takes a new empty `<Carrier folder>/sessions/scratch/<uuid>` when the first message is sent, never reopens it for another session, and deletes it with the session, files included ([0105](../adr/sessions/0105-a-scratch-session-works-in-a-folder-of-its-own-that-is-never-a-project.md)).
It shows its states and subagents like any session, has the sessions MCP, and is archived and deleted by the clock on shorter ages of its own (3 and 7 days by default).
A session an agent creates from a scratch session is another scratch session.
It is not a New session draft, which is the plan the app shows before a first message, and it never enters `projects.json`.
_Avoid_: draft (taken by New session draft), throwaway session, session without a project, sandbox (it isolates nothing).

**Approval** - What a session waits on the person for before its turn goes on: a permission for a tool, a plan to accept, or questions to answer.
Answered once, from any device, it leaves one line in the conversation.
_Avoid_: prompt (what is told to an agent), request, permission (one of the three).

**Call** - A conversation by voice with Carrier: the person talks and the operator answers aloud ([0114](../adr/sessions/0114-a-voice-call-is-a-session-that-speaks-and-the-voice-stays-on-the-mac.md)).
One made from a phone runs on the host it calls ([0121](../adr/audio/0121-a-call-from-a-phone-runs-on-the-host-and-the-phone-is-its-microphone-and-speaker.md)).
_Avoid_: voice mode, dictation (that writes what is said where the person types), tool call (what an agent does).

**Operator** - The session that answers a call: one of its own for each call, marked as a call and in a folder under `sessions/calls` ([0115](../adr/sessions/0115-each-call-is-a-session-of-its-own-with-its-own-folder-and-age.md)), that tells how the other sessions are going and passes on to them what the person says. It is in no list: its conversation has a window of its own.
_Avoid_: assistant, orchestrator (that is Carrier's), voice (that is what it speaks with).

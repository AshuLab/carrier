# Sessions across hosts

Status: spec
Source: AshuLab/carrier#2264

## Problem

A person with several hosts has to carry work between them by hand: open a session on the other one, explain the task again, and come back for the answer.
They want a request to run where it fits best, for four reasons that come up in different order: to free the machine in front of them, to use something only another one has (an account, a system), to have it go on with the laptop closed, and to chain agents without watching.
They want to write "have `@Astra` review it and `@Neon` build it on `@Mac mini`" and have the agent do it, or say before it starts what cannot be done and what could be done instead.

Today `session_create` refuses any `host` but its own, and only the app knows the other hosts: their addresses are in `ServerRegistry` and their tokens in the Keychain of that device.

We know it is solved when that message works with the app closed after it is sent, the created session shows under its host in the person's list, and its answer wakes the agent that asked.

## Solution

### `@` names a host

The `@` list gets a third group, the linked hosts, and the pick puts a tag with the host's icon and name in the message.
A host that does not answer is listed dimmed and cannot be picked.
On the wire it is a third kind of reference, `{ kind: 'host', token, serverId, name }`, and the agent receives it in words, as the other two ([sessions-an-agent-can-reach](sessions-an-agent-can-reach.md#references-on-the-wire)).
It names a server by its own id (`GET /info`), because the app's id for a host means nothing outside that app.

### The person allows a host once, by naming it

The first time a host is named in a session of a server that may not use it yet, the app asks: "Let agents on Studio use Mac mini?"
The question says that those agents get full use of that machine, with the permissions set there.
On no, or when the server cannot reach the host, the message goes as written and the agent says the host is not allowed or not reached.
On yes, the app gives Studio's server the address, the server id and the token when there is one.
The permission ([0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)) is for that pair and in that direction, lasts until it is removed, and is enough for later messages: a host proposed by the agent can be accepted with a plain "yes".
Every linked host can be allowed: on the person's Tailscale, on another account, or through SSH.

The server tries the address itself before it keeps it, and refuses in words when it cannot get there, when the id is another server's or when it is its own.
That matters for an SSH tunnel, whose `127.0.0.1` address only works on the machine where the tunnel is open.

The server keeps the allowed hosts in a file of the Carrier folder that only its user can read, as `server.token`.
A token never goes to an agent, a tool's answer, a transcript or a log.
The permission is removed in Settings › Remote Hosts, under each host, which lists the servers that may use it.
Removing a host from the app removes its permissions too, and the app names the servers that did not answer, which keep theirs.
When a host refuses the token (it was renewed), the agent is told to have the person name the host again, which sends the new one.

### The agent asks what is possible before it starts

| Tool | Change |
|---|---|
| `host_list` | New: this host and the allowed ones, each with its name, whether it answers, whether its version fits, and its accounts with whether each program is found |
| `account_list` | `host` takes an allowed host; `models: true` lists its models, which starts its agents and is slower |
| `project_list` | `host` takes an allowed host |
| `session_create` | `host` takes an allowed host |

`offers`, `agentOptions` and `listProjects` already answer all of this on each host ([0079](../adr/server/0079-a-host-says-its-own-models-and-accounts.md)).
The instructions tell the agent to check every part of a request before it starts the first one, and to propose an alternative and wait for the person when something is missing, never to change the host or the account by itself.
`session_create` checks again and creates nothing when something is missing; its refusal says what that host does have.
"Available" means the host answers, the program is found and the model is listed: an expired login or a spent quota shows only when the session starts.

### The session is created by the host it lives on

The creator's server asks the other one with a new request that carries the task, the account, the model, the effort, the project or the repository, and where it comes from (server id, session id, `requestId`).
The other host applies its own rules to it: its accounts, its registered projects ([0104](../adr/sessions/0104-an-agent-names-the-project-of-a-session-it-creates-from-the-registered-projects-only.md)) and its permissions.
The session starts with the permissions the person set there for new sessions of that account, as if they had opened it on that host, whatever the creator's are ([0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).
The same `requestId` answers the same session, so a lost connection never creates two.
With no `project`, it is the one registered there with the same `origin` repository as the creator's, when exactly one matches.
With none or several, or a creator with no repository, nothing is created and the refusal lists the projects, so the agent asks.
The creator's server keeps a row for each session it created elsewhere, which also counts towards the limit of four working at once.

In a repository the session always works in a worktree of its own, cut from the default branch after the usual fetch ([0037](../adr/projects/0037-a-new-worktree-is-cut-from-the-remote-branch-by-default-and-choosing-a-project-fetches-it.md)), and never in the project's own folder.
A worktree does not bring what is only on the creator's machine: when the task is about work that is not pushed, the agent says so before it starts and asks whether to push it.
It never pushes by itself, and the task it sends names the branch or the pull request.

### The answer comes back because the creator's server watches

The host of the created session decides when its first task ended, as today, and keeps the outcome and the answer on that session's row.
The creator's server subscribes to that host, reads the outcome when it is told of a change or when it connects again, and wakes the creator once ([0099](../adr/sessions/0099-the-end-of-a-created-sessions-first-task-wakes-its-creator-once.md)).
The other host needs no way back, and an answer that came while either side was down is not lost.
It connects only while a session it created there has not answered: a client that stays connected keeps the other host's sessions service from ending when it is idle.
For the same reason, a pending answer has to keep the creator's own service running, which today ends a minute after its last client leaves with no session live (`src/sessions/idle.ts`), and with it whoever was watching.
A session that waits for an approval gives its "Needs you" row the same way.
The cards in the conversation name the host and open the session there; on a device that does not have that host linked they have no link.

### Versions

A host with another protocol version is listed as such and takes no session.
A host of the same protocol that lacks these requests says nothing about them in `offers`, as with `steer`, and is treated the same way.

### Security

A token is full control of a machine, so whoever controls a server also reaches the hosts it was allowed.
An agent that can run a shell as the same user can read the file, as it can read `server.token` today.
The question to the person says this in plain words.
Text an agent reads in a turn of the person could talk it into using an allowed host; the other host's own permissions are what bounds that.
Only a turn the person started creates a session on another host, as on its own ([0090](../adr/sessions/0090-a-session-an-agent-drives-never-does-more-than-the-agent-could.md)).

## Scope

1. The server keeps an allowed host (address, server id, optional token) in a file only its user reads, lists them without the token and removes one - done when it survives a restart, the file's mode is 0600 and no reply, tool answer or log line holds the token - seam: the requests of `src/sessions/server.ts`, in `server.test.ts`.
2. A host is tried before it is kept - done when an address that does not answer, one of another server id, the server's own and a refused token each keep nothing and answer their own code - seam: a real gateway on loopback, as `src/connection/remote/gateway.test.ts` starts one.
3. `host_list` answers this host and the allowed ones, with whether each answers, whether its version fits and its accounts - done when a host that is down or of another version is in the answer as such, and does not hold up the others - seam: the MCP server, in `src/sessions/mcp.test.ts`, with a fake of the port to another host.
4. `account_list` and `project_list` take an allowed `host` - done when they answer that host's own, and a host that is not allowed is refused in words - seam: the same.
5. The `@` list has the linked hosts and the pick sends a host reference - done when the message on the wire holds `{ kind: 'host', token, serverId, name }`, the agent reads the host in words with no `@`, and one that does not answer cannot be picked - seam: `SuggestionsTests` and `ReferencesTests` in `CarrierCoreTests`, `src/sessions/references.test.ts`.
6. Naming a host its server may not use asks the person first - done when yes gives the permission and then sends, no sends without it, a second message does not ask, and a renewed token is sent again - seam: the logic in `CarrierCore` over `ScriptedTransport`; what is drawn, by the `macos-ui-change` procedure on the Mac and by hand on the iPhone.
7. The person removes a permission in Settings › Remote Hosts, and removing the host removes them all - done when the server no longer lists it, and the servers that did not answer are named - seam: `CarrierCoreTests/Server`; what is drawn, as in 6.
8. `session_create` with an allowed `host` creates the session there - done when it is in that host's list in a worktree of its own, with that host's default permissions whatever the creator's are, and the same `requestId` answers the same session - seam: `createSessions` with its fakes in `src/sessions/sessions.test.ts` for each side, and one test with two real services on loopback.
9. With no `project`, the one with the same repository is used - done when one match creates it, and none, several or a creator with no repository create nothing and list the projects - seam: `src/sessions/sessions.test.ts`.
10. What is missing is said and nothing is created - done when an unknown account, one whose program is not found, a model that is not listed, a host that is down and one of another version each refuse with what there is instead - seam: `src/sessions/mcp.test.ts`.
11. The end of the first task wakes the creator once - done when it does after the connection was cut, after either service restarted and after the creator was closed for being idle, and never twice - seam: `src/sessions/sessions.test.ts` with `FakeClock`, and the test of two services.
12. A pending answer keeps the creator's service running, and nothing pending leaves no connection open - done when the idle rule waits for the first and the other host sees its client leave in the second - seam: `src/sessions/idle.test.ts` and the test of two services.
13. The cards of a created session name its host and open it there, "Needs you" included - done when each state is drawn, and there is no link on a device without that host - seam: `CarrierCoreTests` with a fixture; what is drawn, as in 6.
14. The agent checks the whole request first, proposes and waits when something is missing, and asks before it pushes - done when the instructions say so and name every tool - seam: `src/sessions/instructions.test.ts` for the text; what an agent does with it has no test, and is tried by hand with Claude and Codex.
15. It works between two devices of one tailnet with no token - done when the example of the Problem runs whole between them - no tests, and no ticket: the person tries it before the epic is merged, since it needs two machines and their Tailscale account; a Linux virtual machine with the standalone `carrier server` counts as one.

## Decisions

- Who may use a host, where its token is kept and what permissions a session starts with there: [0126](../adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md).
- The sessions service reaches another host through a port with a fake, like the engine's; the real one is a WebSocket client that speaks the sessions service's protocol, with `ws`, which is already a dependency.
- The request that creates a session from another host is a new one and not `open`: it carries the origin, answers a repeated `requestId` and resolves the repository, none of which a front-end needs.
- A host says in `offers` that it takes these requests, as with `steer`, so the protocol number does not change.
- The other host keeps the end of the task on the session's own row and the creator's server reads it; the row the creator's server keeps says whether the creator was told, so it is told once.
- Accounts on a harness with no permission levels stay out, as for a session created on the same host.
- Stories 8 to 13 ship together: a session that never answers is worse than none. Stories 1 to 7 are of use before them, since the agent can already say what is possible.
- The connection was tried on 2026-12-28 between a client and a second Carrier folder on one Mac, over loopback with a token: reading the offers, models and projects, an answer read after the connection was cut and after both processes restarted, and a 401 for a missing, wrong or renewed token.
- The person who asked for this has no second machine today, so story 15 is what stands in for daily use.

Lost:

- The app carrying the request between servers: it works only while the window is open and makes the presentation layer a router.
- Only hosts that need no token: simpler, but a linked host that cannot be named has no explanation the person would accept.
- Copying every linked host and token to every server: it spreads full control of each machine to all the others before anybody asked.
- A switch for each host in Settings: the question at the first mention asks the same when it means something.
- Naming the host with `@` in every conversation, as a session ([0089](../adr/sessions/0089-an-agent-reaches-another-session-only-when-the-person-named-it.md)): that rule keeps an agent from reading other conversations, and here it only hands a task to a machine of the person.
- The higher of the two permission levels, as on one host: a creator that asks for nothing would start one that asks for nothing on a machine set up to ask.
- `project` always required: the same repository is what the person means nearly every time.
- The other host calling back when the task ends: it would need access to the creator's host.

## Out of scope

Going on with the created session from the creator: the person opens it in the app.
Provider runs on another host: a run works in its parent's folder and ends with it.
`session_read`, `session_send`, `session_stop` and `session_wait` on a session of another host, and naming one with `@`; the person opens it in the app.
Creating a session on another host from a voice call.
Moving a session from one host to another (one already under way does not follow the person when the laptop closes; one created on the other host goes on), and copying code between hosts.
Cloning the project on a host that does not have it.
Adding a host: Settings keeps the connection flow.

The web client was left out of the first version and has it since, with the rules of the apps: `carrier web` gives the permission, since its page never has a host's token ([web](../web.md#other-hosts)).

# 0067 - The chat host owns every config file of the Carrier folder, and the engine only reads `engine.json`

- Status: proposed; amended by [0088](../app/0088-the-epic-automation-is-called-fleet-and-the-app-creates-engine-json-through-the-host.md): the host also makes `engine.json`, once, when the app's Fleet setup asks
- Date: 2026-12-03

## Context

[0053](0053-a-carrier-config-file-has-one-owner-process-and-a-front-end-writes-it-through-that-process.md) made the engine the owner of `engine.json` and the chat host the owner of `chat.json`, `projects.json` and `providers.json`, and has a front-end ask the owner on its socket, or run `carrier config` when no owner answers.
That settled writing with the engine stopped, but a front-end also learns what it may show from the owner's hello: the app reads `skills`, `skillList`, `skillCreate`, `extraReviewers` and `reload` from the engine's.
With the engine stopped there is no hello, every one of those is false, and Settings falls back without a word to the screens that existed before them: a text field where there is a picker, no way to write a skill, no list of what the harness finds.
Validation is not part of that hole: `carrier doctor --json` runs as a process of its own, works with the engine stopped.
But nothing runs it unless the person opens one of those pages, so a repo of `engine.json` that is not a project of `projects.json` was first seen when the engine refused to start.

The engine stopped is a normal state, not an accident: a person leaves it off to spend no tokens and start no agents, and a new person configures everything before the first start.
Settings has to be the same with it off as with it on, and a person has to be able to do everything there.

The chat host is already what the app talks to the whole time it is open: the app starts it at open, again when Settings closes and when a session starts, and an attached client keeps it alive.
It already answers `config`, `projects`, `providers`, `health`, `githubRepos` and `repoBranches`, holds three of the four files, and starts with only the Carrier folder ([0016](0016-carrier-keeps-everything-in-one-folder-with-a-subfolder-per-process.md)).

## Decision

The chat host is the config owner of all four files.
Every request that reads or changes `engine.json` (watching, behavior, agents, roles, extra reviewers, skills and their list, creating a skill) is answered on the chat socket and announced in its hello, and leaves the engine's control socket.
The doctor stays the process it is.
The engine's socket keeps what only a running engine can answer: the epics, their files, resuming and recovering them, and `reload`.

After the host writes `engine.json` it sends `reload` to the engine when one answers and reports what it did (applied, refused with the reason, or not running), as 0053 asks of the owner.
The engine reads the file when it starts and on `reload`, and does not need the host: `carrier start` works on a machine with no app, and `carrier config` still writes through the same code and reloads the engine when no host answers (a first run, no app).

An `engine.json` that does not pass its schema never stops the host from starting: Settings shows it as a problem on the page that reads it, and the person fixes it there.
The engine still refuses to start on one.

Settings shows the same controls whatever runs.
What only means something with a live engine (the running epics, "applies to the epics that start from now on") says that the engine is off and does not disappear or pretend.

Nothing here is backwards compatible: the app, the engine and the host are released together, so the app no longer reads capabilities for what moved and the screens that existed for their absence are deleted.
A host older than the app, which the lifecycle can leave running while a session works, is the version mismatch the app already reports, not a degraded Settings.

The process, its command (`carrier chat-host`), its folder (`chat/`) and its socket (`chat.sock`) keep their names in this change, and what is added is named for what it does (config, skills, validation) and not for the chat; renaming them is decided once it all works.

## Alternatives considered

A new process for config and data.
It names the role exactly, but it adds a second always-on process with its own lock, socket and lifecycle for what the chat host already is to the app, and two owners of `projects.json` and `providers.json` would have to give way to it.

The engine stays the owner and the app asks `carrier config` when it is stopped.
It needs no new owner, but every read starts a Node process for a few hundred milliseconds, the list of skills (slow, kept for a minute) has no process to keep it in, and the app would carry two ways of reading, by socket and by command, for the same screen.

The app keeps a table of what each version can do and shows the full screens when the engine is stopped.
It hides the symptom, but it is a second copy of the contract, it drifts with every release, and it still cannot validate or write without a process that knows the rules.

Rename the host first.
The change is mostly mechanical and wide (the command, the person's folder, the socket, the apps, the documents) and would bury the move of responsibilities in a review that cannot be read; the name is better chosen when the process has settled into what it does.

## Consequences

Settings stops depending on the engine for anything it can configure, and a config mistake is seen where it is made.
The silent fallback is gone as a class: the one remaining way to see less than the full screens is a host that does not answer or is older, and the app says so.

The host loads the engine's schema and reads `engine.json`, which 0016 removed so that a person could chat with no engine configured: it does so without needing the file to be valid, and a broken `engine.json` is data to report.
The name "chat host" is wrong for a while and the glossary says what it holds.

The requests and capabilities that move are a contract change between the app, the host and the engine, with goldens and fixtures on both sockets; the Swift flags (`canEditSkills`, `canListSkills`, `canCreateSkills`, `canEditExtraReviewers`) and the screens for their absence go, and `ContractTests` cover the host's hello instead of the engine's.

This amends 0053 where it names the engine as the owner of `engine.json`, and 0016 where it keeps the host independent of the engine's config.

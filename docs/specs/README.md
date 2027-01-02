# Specs

Specs are history: each one records why something was decided at the time it was built.
For how Carrier works today, read the area docs under `docs/macos/` and [the configuration guide](../configuration.md).
A later spec can change what an earlier one decided, so the status of each says whether it was built and whether something replaced it.

Specs of one area that build on each other are listed oldest first.

## Engine and orchestrator

- [autonomous-orchestrator](autonomous-orchestrator.md): the engine that runs ready epics with an author and a reviewer. Implemented (v0.1.0).
- [review-observations-pass](review-observations-pass.md): the author answers what a review leaves before the epic is ready. Implemented (v0.1.0).
- [shared-identity](shared-identity.md): one GitHub identity for author and reviewer, and a persona per role. Implemented (v0.1.0), superseded in part by ADR 0021.
- [forge-token-renewal-in-agent-runs](forge-token-renewal-in-agent-runs.md): a Forge bot's token is renewed during a long run. Implemented (v0.1.0).
- [agent-failures-say-why](agent-failures-say-why.md): a failed execution records its failure kind. Implemented (v0.1.0).
- [github-unavailable-says-why](github-unavailable-says-why.md): GitHub being down is told apart from other failures. Implemented (v0.1.0).
- [repo-listing-paged](repo-listing-paged.md): the repo list is browsed a page at a time. Implemented (v0.1.0).
- [choose-the-agent-option-per-epic](choose-the-agent-option-per-epic.md): an agent option per role and failover when credits run out. Implemented (v0.1.0), superseded in part by ADR 0021.
- [engine-in-the-carrier-folder](engine-in-the-carrier-folder.md): the engine keeps its files in the Carrier folder. Implemented (v0.1.0).
- [engine-start-is-quick](engine-start-is-quick.md): the engine starts without waiting for GitHub. Implemented (v0.4.0).
- [settings-apply-without-restart](settings-apply-without-restart.md): the engine reloads its configuration on request. Implemented (v0.4.0).
- [unattended-triage](unattended-triage.md): Fleet prepares an issue a person labelled for triage, with Solve's triage and preparation skills. Spec.
- [labels-and-skills-the-person-names](labels-and-skills-the-person-names.md): labels and skills the person names.
- [engine-never-stuck](engine-never-stuck.md): the engine never leaves an epic stuck.
- [several-reviewers-and-a-lead](several-reviewers-and-a-lead.md): several reviewers and a lead.
- [review-to-trust-and-intake](review-to-trust-and-intake.md): a review to trust, and an intake in order.
- [config-without-the-engine](config-without-the-engine.md): everything in Settings can be configured with the engine stopped. Spec.
- [extra-reviewers-with-a-name-edited-through-the-engine](extra-reviewers-with-a-name-edited-through-the-engine.md): an extra reviewer has a name, and the app adds and changes it through the engine. Spec.

## Command line, install and updates

- [carrier-terminal-experience](carrier-terminal-experience.md): the terminal panel and running in the background. Implemented (v0.1.0).
- [carrier-installs-with-homebrew](carrier-installs-with-homebrew.md): installing the command and the app with Homebrew. Implemented (v0.1.0).
- [carrier-updates-itself](carrier-updates-itself.md): the app updates itself and brings the engine up to date. Implemented (v0.2.0).
- [init-one-block-per-role](init-one-block-per-role.md): `carrier init` asks the accounts first, one closed block per role and the repos last, with a way back and a flag for every question. Spec.
- [orchestrator-profile-in-init](orchestrator-profile-in-init.md): the orchestrator's profile in init and in the failure that needs it.

## Sessions service

- [sessions-service](sessions-service.md): a process that holds chat sessions with any provider's agent. Implemented (v0.1.0).
- [session-worktrees](session-worktrees.md): a session can work in its own worktree. Implemented (v0.1.0).
- [workspace-sources](workspace-sources.md): a new session's folder, repository or new project. Implemented (v0.1.0), superseded in part by session-prepared-on-first-message.
- [sessions-in-the-carrier-folder](sessions-in-the-carrier-folder.md): the sessions service lives in the Carrier folder and the app starts it. Implemented (v0.1.0).
- [session-lifecycle](session-lifecycle.md): sessions are archived and deleted by the clock. Implemented (v0.1.0).
- [session-prepared-on-first-message](session-prepared-on-first-message.md): a new session is a plan prepared when the first message is sent. Implemented (v0.1.0).
- [sessions-mcp-engine](sessions-mcp-engine.md): the sessions service serves an MCP to the agents of its sessions. Implemented (unreleased); its exclusion of a tool that sees another session is lifted in part by switch-and-delegate-between-agents, for a parent and its children's `session_read`.
- [switch-and-delegate-between-agents](switch-and-delegate-between-agents.md): a session changes agent and hands work to other agents. Spec, epic #1024.
- [delegate-from-any-mode](delegate-from-any-mode.md): a session delegates in any mode, with no approval, and a child runs at its parent's permission level. Spec, epic #1129.
- [sessions-an-agent-can-reach](sessions-an-agent-can-reach.md): an agent reads, creates and drives other sessions, and delegates to an account, all named with one `@` list. Spec, epic #1864.
- [sessions-between-sessions](sessions-between-sessions.md): three kinds of work between sessions (subagent, provider run, created session) drawn as one family of cards, `session_wait`, and one wake-up of the creator when a created session's first task ends. Spec, epic #1982.
- [sessions-across-hosts](sessions-across-hosts.md): the person names a linked host with `@`, and an agent checks what it has and creates a session on it. Spec, epic #2264.
- [session-titles-from-a-text-generator](session-titles-from-a-text-generator.md): a local model writes the session titles, chosen in Providers. Spec, epic #1196.
- [sessions-that-open-fast](sessions-that-open-fast.md): a session opens from what the app kept and the service answers any stretch of a transcript. Spec, epic #1902.
- [html-pages](html-pages.md): an agent shows an HTML page in the conversation with `html_show`, and the apps draw it with no network. Implemented, unreleased.
- [agent-names-the-project-of-a-created-session](agent-names-the-project-of-a-created-session.md): an agent asked to start a session in a project names it, from the registered ones. Spec, #2054.
- [background-processes-apart-from-the-turn](background-processes-apart-from-the-turn.md): what an agent leaves running is shown apart from its turn. Spec.
- [scratch-sessions](scratch-sessions.md): a disposable session that belongs to no project. Spec, #2055.
- [session-drafts](session-drafts.md): what is written and not sent is kept by the server and seen in the sidebar. Brief.
- [session-fork](session-fork.md): a session goes on from the end of an earlier turn as another one. Spec.
- [steer-mid-turn](steer-mid-turn.md): a message goes into a running turn without stopping it. Spec, #2172.
- [server-front-door](server-front-door.md): the app as a front end of a server, local or remote. In progress (draft PR #1827); the hand-off.
- [server-page-and-devices](server-page-and-devices.md): the Server page in order, the devices that use a server and the network map. In progress.
- [subagents-in-the-chat](subagents-in-the-chat.md): the chat shows what the agent waits on and what its subagents do.
- [worktrees-start-from-remote](worktrees-start-from-remote.md): a new worktree starts from the remote branch.

## Usage

- [usage-and-limits](usage-and-limits.md): live quotas and the history of what was used, in the app and `carrier usage`. Implemented (unreleased).

## macOS app: window and sidebar

- [macos-app](macos-app.md): the first macOS app, a menu bar item and a window over the control socket. Implemented (v0.1.0), superseded in part by macos-app-redesign.
- [macos-app-redesign](macos-app-redesign.md): the redesigned window and the data behind it. Implemented (v0.1.0), superseded in part by sidebar-home-sessions-carrier.
- [sidebar-rows-title-first](sidebar-rows-title-first.md): a sidebar row names its epic by title. Implemented (v0.1.0).
- [sidebar-home-sessions-carrier](sidebar-home-sessions-carrier.md): the sidebar keeps Home, Sessions and Carrier apart. Implemented (v0.1.0), superseded in part by sidebar-flat-sections.
- [sidebar-flat-sections](sidebar-flat-sections.md): the sidebar's sections lose their cards and open flat. Implemented (v0.1.0).
- [command-palette](command-palette.md): a palette to move around the app and start things from the keyboard. Spec.
- [macos-app-as-the-base-for-a-web-front-end](macos-app-as-the-base-for-a-web-front-end.md): the macOS app is reorganized as the base a web front-end is built on.

## macOS app: epics

- [macos-app-github-links](macos-app-github-links.md): slices and review threads link to GitHub. Implemented (v0.1.0).
- [subagent-cards](subagent-cards.md): the Agent output tab tells each slice of a ship session apart. Implemented (v0.1.0), superseded in part by agent-output-quiet-log.
- [finished-epics-in-view](finished-epics-in-view.md): merged and cancelled epics stay in view. Implemented (v0.1.0).
- [earlier-sessions](earlier-sessions.md): open the sessions the Agent output tab folded away. Superseded by fleet-timeline-and-answers.
- [pipeline-strip-states](pipeline-strip-states.md): the pipeline strip shows where an epic is, with no times. Implemented (v0.1.0), superseded by fleet-timeline-and-answers.
- [resume-a-stopped-epic](resume-a-stopped-epic.md): a stopped epic can be resumed from the app. Implemented (v0.1.0).
- [slices-tab-all-slices](slices-tab-all-slices.md): the Slices tab shows every slice, up to date. Implemented (v0.1.0).
- [agent-output-quiet-log](agent-output-quiet-log.md): the Agent output tab reads as one quiet, ordered log. Implemented (v0.1.0).
- [file-diff-in-files-changed](file-diff-in-files-changed.md): a changed file opens to the edited fragment. Implemented (v0.1.0); its tab was removed by fleet-timeline-and-answers.
- [fleet-timeline-and-answers](fleet-timeline-and-answers.md): each epic is one timeline, and a stopped epic is answered from the app. Implemented (unreleased).
- [fleet-live-activity](fleet-live-activity.md): the step of this Mac's epics in the Dynamic Island and the menu bar. Implemented (unreleased).

## macOS app: sessions

- [sessions-in-the-app](sessions-in-the-app.md): holding a session with an agent from the app. Implemented (v0.1.0).
- [file-explorer](file-explorer.md): a read-only explorer beside the conversation, to read what the agent names and what it changed without Finder. Spec.
- [chat-composer](chat-composer.md): the message box and what surrounds it as pieces that leave the conversation still. Spec, epic #2129.
- [session-preparation-in-the-log](session-preparation-in-the-log.md): the steps that prepare a session are lines of its conversation and not a card. Spec, #1968.
- [subagents-in-the-header](subagents-in-the-header.md): subagents have a place of their own in the window header. Spec.

## macOS app: settings

- [health-check-in-the-app](health-check-in-the-app.md): the app checks that Carrier has what it needs. Implemented (v0.1.0); the Settings Health page was removed (2026-12) and the rest by [ADR 0085](../adr/app/0085-carrier-no-longer-checks-the-health-of-the-machine-after-the-first-run.md).
- [settings-app-group](settings-app-group.md): Settings gets groups, with an App group and a Legacy group. Implemented (v0.1.3).
- [providers-in-settings](providers-in-settings.md): the Providers page and `providers.json`. Implemented (v0.2.0).
- [repos-in-settings](repos-in-settings.md): the Repos page. Implemented (v0.2.0).
- [projects](projects.md): the Projects page, a project as an entry of `projects.json`, its worktrees and disk, its actions. Spec.
- [one-clone-per-project](one-clone-per-project.md): one clone per repository shared by the sessions service and the engine, every folder a project, one sheet to choose where to work. Spec.
- [agents-in-settings](agents-in-settings.md): the Agents page for the three roles. Implemented (v0.2.0).
- [updates-in-settings](updates-in-settings.md): the Updates page and Check for Updates. Implemented (v0.3.0).
- [behavior-in-settings](behavior-in-settings.md): the Behavior page in the Carrier group. Implemented (v0.4.0).
- [engine-in-settings](engine-in-settings.md): the Engine page in the Carrier group. Implemented (unreleased), superseded in part by ADR 0088: the page is merged into Server, Identities and Behavior, the group is Fleet and the app sets Fleet up.
- [sessions-in-settings](sessions-in-settings.md): the Sessions page in the Chat group. Implemented (unreleased).
- [roles-and-identities-in-settings](roles-and-identities-in-settings.md): Agents becomes Roles with every reviewer and the lead, and Identities a page of its own. Implemented (unreleased).
- [more-themes-in-a-scrolling-gallery](more-themes-in-a-scrolling-gallery.md): many more themes, in a gallery that scrolls sideways. Spec.
- [skills-picked-from-what-the-harness-finds-and-created-in-the-app](skills-picked-from-what-the-harness-finds-and-created-in-the-app.md): the skills of a role are picked from the ones its harness lists, and new ones are written in the app. Spec.
- [skills-the-person-names-from-init-and-the-app](skills-the-person-names-from-init-and-the-app.md): each stage can run a skill of the person's, named from `carrier init` and from Settings. Spec.
- [worktree-state-in-projects](worktree-state-in-projects.md): the state of each worktree of a project says where its work is. Spec.

## macOS app: dictation

- [dictation-in-the-app](dictation-in-the-app.md): dictating into the message box with local speech models. Implemented (v0.4.0).
- [dictation-live-and-fast](dictation-live-and-fast.md): the model ready before the press, firm and tentative text, Parakeet over whole sentences. Spec.
- [global-dictation](global-dictation.md): one shortcut dictates into the focused field of any app, as a toggle or while it is held.

## macOS app: keep awake

- [keep-awake](keep-awake.md): keeping the Mac from sleeping by hand or while agents work. Implemented (unreleased).

## macOS app: terminal

- [embedded-terminal-core](embedded-terminal-core.md): native `GhosttyKit` terminal core with tabs, split panes, persistence, settings, and process close guards. Implemented (core and app UI wired), superseded in part by [carrier-terminal-replaces-ghostty](carrier-terminal-replaces-ghostty.md) and ADR 0064: the Ghostty surface is replaced by `CarrierTerminal`; the tabs, split tree and persistence stand.
- [carrier-terminal-replaces-ghostty](carrier-terminal-replaces-ghostty.md): Carrier's own terminal, `CarrierTerminal`, replaces the Ghostty surface in the app. Implemented (epic #1696, unreleased).
- [terminal-settings-by-type](terminal-settings-by-type.md): Settings › Terminal reorganised by type into nine screens with a pinned live preview, fine-tuning folds and restore icons, drawn by the terminal package. Implemented (epic #1696, unreleased).
- [terminal-sidebar-groups-and-status](terminal-sidebar-groups-and-status.md): the terminals of the sidebar in groups, with pins and icons. Spec, superseded in part.

## iPhone and iPad

- [apple-package](apple-package.md): the core and the pieces of the Mac app in a package that the iPhone app shares. Spec, #2017.
- [iphone-app](iphone-app.md): the first iPhone app: the sessions of every host, their chat and their approvals. Spec, epic #2036.
- [iphone-connection-notices](iphone-connection-notices.md): one notice for each screen when a host does not answer, and what an empty screen says. Implemented.
- [fleet-on-iphone](fleet-on-iphone.md): the epics of every host in one list on the iPhone, the iPad and the Duo, and what a person can answer from there. Spec.

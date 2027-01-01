# The iPhone app's fixture mode

`--fixture` starts the app on fake servers and keeps nothing: no Keychain, no file, no network.
`Carrier/Fixtures/hosts.json` (bundled with the app) lists them, each a WebSocket on loopback played by `CarrierCore`'s `FixtureHosts`, with the sessions the file gives it:

- `Mac Studio` and `Work Mac` answer (`"access": "open"`: `GET /info` and the sessions, no token, like an own device on Tailscale).
- `Home server` asks for a token (`"access": "token"`: 401 until `Authorization: Bearer fixture-token`, `FixtureHosts.token`).
- `build-box` does not answer (`"access": "down"`: nobody listens, the connection is refused).

The fixture servers also answer archive, rename and delete (a working session refuses the first and the last: "Stop the session first"), keep pins, snoozes and seen marks, and push the change notice.

Launch it on a booted simulator you picked by UDID: `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture`.
The servers that answer take allowed hosts, so the `@` list has a Hosts tab, and each keeps the hosts it is allowed; Work Mac cannot reach Mac Studio (`cannotReach` in `hosts.json`), to see that said.
The Simulator has no camera, so fixture mode helps walk the onboarding (`PhoneServers.swift`, `FixtureScript`):

- `--fixture-empty`: the fake servers run but none is added, so the app opens on the onboarding.
  The address form lists each as a chip whose tap plays scanning its code (`Home server + token` is the code with the token, `lab (older)` a server on protocol 1 for the "different version" state, `build-box` the one that does not answer).
- `--fixture-many <n>` gives each answering server n more generated sessions (12 projects, every state, agents, worktrees, pins, snoozes, archived), to scroll a long list; `--fixture-host-down` stops the first server 8 seconds in, so its rows stay, dimmed; `--fixture-hidden <name>` hides that server from Sessions, as Show in Sessions off in Edit host does.
- `--fixture-no-sessions` gives every server no sessions (the empty list), `--fixture-all-down` stops every server 8 seconds in (Home server is given its token first), so no server answers and the last rows stay, and `--fixture-hidden all` (or a comma-separated list of names) hides them.
- `--fixture-bg <subagents|processes|runs|created|four|ended>` opens the chat of the session "Background: <state>" with that background work (running and ended subagents with a failed and a stopped one, a process that runs and two that ended, a run that needs you, created sessions, all four at once, only ended ones); `--fixture-bg-page <subagents|runs|created|processes>` goes on into that page and `--fixture-bg-subagent <title>` into that subagent's view.
- `--fixture-step <welcome|connect|done>` opens the onboarding on that step.
- The splash does not show in fixture mode unless `--fixture-splash` is given; `--fixture-tailscale <on|off>` says what the connect step finds instead of looking at the network; `--fixture-scan` makes Scan code open its screen on the Simulator, with no camera under it.
- `--fixture-older` adds `lab`, a server on protocol 1, so the hosts show "needs an update"; `--fixture-open <servers|server|usage|network|edit|icon|add|remove|calls|projects>` (with `--fixture-server <name>` for which host) opens that screen, with no tapping; `--fixture-tab <sessions|fleet|projects|servers|settings>` opens the app there: on an iPhone `servers` opens the side menu and `settings` its page over Sessions.
- Mac Studio and Work Mac run Fleet: `FixtureEngine` answers behind their gateways from `Fixtures/fleet.json`, epics in every state in the shape of `apple/Tests/Fixtures/timeline-epics.json`, with their times moved to the launch.
  What is done to them (pause, resume, an answer) stays until the app closes.
  `--fixture-fleet <idle|none|paused|stopped|repo|old|connecting>` shows one case: nothing to do, no Fleet anywhere, the first host paused or refused a repository, the second one stopped 4 seconds in, too old for claims or still connecting.
  `--fixture-epic <issue>` opens the page of that epic, and `--fixture-epic-agent` the session of its newest agent over it; the agents of the running ones do one thing more every 3 seconds.
- `--fixture-open code` shows the pieces that draw code, and `--fixture-code-at <block|long|file|diff>` scrolls to one; `--fixture-open feed` shows the feed's views of the agent's work, and `--fixture-feed-at <steps|live|failed|handover|handback|prep>` scrolls to one.
- `--fixture-no-projects` leaves every host with no project.
- `--fixture-open call` shows a call with no sound and no host, walking through what it does; `--fixture-call <joining|hearing|thinking|speaking|asking|muted|stopped>` stays on one, `--fixture-call-words` shows what is said and `--fixture-call-write` the message box.
- `--fixture-project-page <name>` opens the Projects tab on that project's page (the first project of that name), `--fixture-project-sessions` goes on into the list of its sessions and `--fixture-project-at disk` scrolls the page to Worktrees and disk, with no tapping.
  The fixture servers answer what the page asks (`listProjectDisk`, `listProjectRefs`, `checkProjectRefs`, `findFinishedRefs`, `listProjectWorktrees`) from the `page` of a project in `hosts.json` (`measuredAgo`, the main clone, the worktrees with their category, branch, size and verdict, and the branches each category holds without one); Check again measures anew, so the time moves to now.
- `--fixture-enter "<chip name>"` fills the address as that scan would and tries it; `--fixture-token <token>` adds a token (`fixture-token` is the right one).
- `--fixture-share` tells the [share sheet](share.md) of the fixture hosts; "Share a picture", in the showcase at the end of Settings, opens the system's.
- For example, `xcrun simctl launch <udid> dev.ashulab.carrier.ios --fixture --fixture-empty --fixture-step connect --fixture-enter "Home server"` shows the token asked.
A host's `usage` in `hosts.json` is what its Limits and Usage pages read; a window's `resetsIn` (milliseconds) and a day's `daysAgo` are counted from now, and the reply is the same for every range.
A host's `home` is its home directory (`/Users/demo` by default) and its `folders` what Open folder in [New session](new-session.md#fixture-mode) lists.
A host that plays the gateway is `FixtureGate` in front of the host's WebSocket; a new state of a fixture server goes in `FixtureHosts` and `hosts.json`, never in the app.

# The app is a front end of a server

Status: in progress, on the draft PR #1827 (branch `spike/server-front-door`), merged with `main` at 0.27.0 (December 5, 2026). Not released: its CHANGELOG lines are under Unreleased. This page is the hand-off: read it first if you pick the work up. It says what the goal is, what is built and where, the decisions taken and why, how to check it, what was learned the hard way and, in order, what is left.

The records: [ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) (the layers), [0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md) (the app's connection), [0070](../adr/server/0070-the-chat-host-is-the-sessions-service-and-everything-is-renamed-at-once-with-no-compatibility.md) (the rename to sessions service) and [0071](../adr/server/0071-the-app-reads-projects-and-folders-from-the-server-in-use-and-never-from-this-macs-disk.md) (the app reads from the server, never from this Mac's disk), all still "proposed". The words are in [the server glossary](../glossary/server.md): server, service, local connection, remote connection, server in use, This Mac, remote host, folder browser.

## The goal

The macOS app is only a visual layer. Everything it shows (sessions, projects, the files of a folder, the state of GitHub) comes from a **server**, over the **local connection** (a Unix socket) or the **remote connection** (a WebSocket that `carrier server` opens, with a token, over Tailscale). Running on the same Mac as the server must behave exactly like running against another one: no shortcut that reads this Mac's disk. What stays of this Mac by nature, and only when the server in use is This Mac: a folder dragged from Finder, a project's icon image, the move to the Trash, Reveal in Finder and Locate….

The person who asked for it also wants one experience for one host or many: the same chip, heading and menu with a single host as with several.

## The layers, and where each is

```
front ends:   macOS app · carrier CLI · (later) a web front end
                 │ local connection (Unix socket)     │ remote connection (WebSocket + token)
connection:   src/connection/local          src/connection/remote  + src/connection/access
protocol:     src/protocol  (hello, reply, refusal, version; one JSON line per message)
services:     the engine (src/engine…)   the sessions service (src/sessions)   (later) terminal host
```

- **Node.** `src/protocol/`, `src/connection/{local,remote,access}/`, `carrier server` (`src/terminal/cli/`, [cli.md](../cli.md)), the sessions service in `src/sessions/` (renamed from the chat host: `<folder>/sessions/`, `sessions.sock`, `carrier sessions-host`, MCP `carrier-sessions`, `GET /sessions`). New read commands in `src/sessions/browse.ts` and `server.ts`: `hostInfo`, `listProjects`, `listDirectory`; they are in `capabilities` (`macos/Tests/Fixtures/capabilities.json`, regenerated with `UPDATE_FIXTURES=1 pnpm test`). Specs: [sessions-service](sessions-service.md) and `src/sessions/AGENTS.md`.
- **App connection.** `macos/Sources/CarrierCore/Server/`: `Transport`, `UnixTransport`, `WebSocketTransport`, `ServiceConnection`, `ServerRegistry.shared` (the servers, which is in use, tokens in the Keychain), `HostIcon`, `ServerAddress`. `CarrierCore/Connection/`: `SessionsClient` (typed requests to the server in use), `SessionsHost` (its protocol, which the fixture and the tests fake), `HostBrowse.swift` (`HostInfo`, `DirectoryListing`, `HostProject`).
- **Data of the app from the server.** `CarrierCore/Projects/ProjectsModel.swift` (+`+Icons`), `ProjectsList`, `ProjectDisk`, `ProjectSheet`/`ProjectSheetState`, `WorkspaceSources`, `FolderBrowser`/`FolderBrowserModel`; `CarrierCore/Sessions/NewSessionModel+Draft.swift` (`load`, `openPicker`, `loadHostInfo`).
- **Screens.** Settings › Server (`ServerTab`, [settings-server](../macos/settings-server.md)), Settings › Remote Hosts (`ServersTab`, `AddRemoteHostSheet`, `RemoteHostsModel`, `ServerTile`, [settings-servers](../macos/settings-servers.md)), the shared sheet (`Carrier/Features/Projects/AddProject*.swift`, `FolderBrowserView.swift`; `AddProjectHost.swift` has the chip, the heading and switching host; [projects](../macos/projects.md), [new-session](../macos/new-session.md)). Pieces in `CarrierUI/Selects/`: `HostChip`, `HostMenu` (catalogued in [ui.md](../ui.md) and drawn in the Pieces gallery).
- **Fixtures.** `CarrierCore/Fixtures/FixtureServer+Browse.swift` answers the three new requests from the scratch folder; `macos/Tests/Fixtures/chat-directories.json` is the golden listing.

## What is done

1. **Server side:** the remote connection (`carrier server`) with its allowlist, token and frame rules; the shared Unix listener; the protocol module; the rename; the three read commands; tests for each (4227 Node tests).
2. **App connection:** async transports and `ServiceConnection`; the registry and the Keychain; `SessionsClient` over whichever server is in use. Checked end to end with a real sessions service through `carrier server`: a Claude session opened in a folder, two messages, the same session seen from the Unix socket, close, archive, delete (a throwaway test, not committed: it needs a host and spends tokens).
3. **Settings:** the Server page (This Mac's state, Start/Stop) and the Remote Hosts page (list, icon, Add Remote Host… that verifies the server before saving, 580 pt wide, token in a `SecureField`).
4. **Data layer:** `ProjectsModel` and the sheet read from the server in use; `SSHHostAliases` and every direct read of the disk were deleted; the host resolves ssh aliases.
5. **The shared sheet:** the host chip with its popover menu and Add Remote Host…, the host heading, a note under "Your repositories" (where a clone goes, on which host), 800 pt wide, subtitles that say it adds to the server in use (Settings) or that nothing is made until the first message (New session), no "watch this repo" switch and no teal eye, Open a folder… and every Choose… through the app's folder browser, New project with the host, "Will create in …", a name check on the host and a host-down state. The menu has **All hosts** (the default with more than one) and each host as a filter: the list shows every host's projects under its own heading (each other host through a connection of its own), and choosing a host or a project of another host makes it the server in use. Sessions are still one host at a time: Remote Hosts has a Show sessions button per host.

## Decisions worth knowing (and one that was reversed)

- **No local shortcut** (ADR 0071). Resisted more than once: it is cheaper to read the disk when the server is on this Mac, and it is exactly what hides remote bugs.
- **The sheet is one component** for New session and Settings › Projects; do not fork it.
- **Same words for one host or many**, so the sheet looks the same before and after a second server.
- **The host menu is the app's popover** (`.popover`, like `SkillPicker`), not a custom overlay. A first version drew its own overlay with glass: it opened over the chip and clipped, and glass inside the popover's glass drew a second edge. The popover is a separate window and does not take the app's tint: the menu sets `tint(theme.accent)` itself, and the chosen host has `ChosenMark`.
- **A row does not grow under the pointer.** The per-row "Cloned into …" line was moved to one note under the group's title. The cost: **Change…** is gone from the list's rows; a pasted address's card still has it. Say so if you want it back (it could sit by the note).
- **Identity instead of the token, for the person's own devices.** The gateway lets in a connection on a tailnet address whose `tailscale whois` is untagged and of the user this Mac is signed in as (kept 30 s); loopback and SSH tunnels still need the token. The Server page is the switch and, once on, Tailscale (one row: state, address, invite to get an account), SSH (tunnel line) and Token. Pairing for devices of other people is deferred; the token is copied by hand.
- **One switch turns sharing on.** It listens on Tailscale's address when Tailscale runs and on the loopback (for an SSH tunnel) otherwise, because `--listen` only takes those; nothing listens on the local network or the internet by itself.
- **The sheet lists every host's projects, but acts on one.** Reading is per host (a `ProjectsModel` and connection each); acting (repositories, GitHub, clone, New project, the plan) is on the host in use, because the sidebar and the plan still follow one host. Merging the sessions is what is left of stage 2.

## How to check it

- Node: `pnpm typecheck`, `pnpm test`.
- Swift, from `macos/`: `swift build`, `swift test --filter CarrierCoreTests` (3350), `scripts/check-structure.sh` (files ≤ 400 lines, tokens only, no literal paddings), `./build-app.sh`, `scripts/check-app.sh`. `CarrierTerminalStoreTests.aShellThatEndsClosesItsPane` failed in this sandbox before; main's 0.27.0 changed how that test waits, so it may pass now.
- The app on fixtures: `(trap '' PIPE; exec Carrier.app/Contents/MacOS/Carrier --fixture)`; `--fixture --selftest <log>` must end with `end: process still alive`. The procedure is the `macos-ui-change` skill; a real service behind the app is the `dev-sandbox` skill. In the fixture a chosen folder has no `.git`, so the plan says "not a git repository: no worktree"; a real server and a real repository offer the worktree and the branch to start from.
- Change a UI string: edit `design/copy/{en,es}.json`, run `pnpm design`, and keep Spanish in tuteo.
- Looked at by hand on fixtures only. **Not checked:** the sheet against a real remote server (only the Node client and fixtures), Tailscale from a second Mac (only loopback), the host popover in light and dark, the sheet's states for a host that is down, old (no capability) or refusing the token, live events and reconnection from the real app.

## Gotchas learned

- A `Picker` outside a Form draws a boxed pop-up: a sheet opened from a form page inherits `settingsForm = true`, so a sheet root sets `.environment(\.settingsForm, false)` for `SelectMenu` to use its plain face.
- Kill a dev instance by its PID, never `osascript … quit` (that also quits the installed Carrier). Background processes die between shell calls: start with `nohup` in the same call. Use `perl -e 'alarm N; exec @ARGV'` where `timeout` is absent. A stray `carrier server` keeps its port (EADDRINUSE): find it with `lsof -t -i :47791`.
- BSD `sed` does not do multi-line replaces; use a small `python3 -I` script.
- Main's 0.27.0 unified the buttons of Settings' pages (one height, no border, words without an icon, red when they remove something): new buttons there take `SecondaryCapsuleButtonStyle()` with no `controlSize` and no icon.
- `ProjectsModel.swift` was split (`+Icons`) to stay under the 400-line check; do the same before it passes it again.

## What is left, in order

1. **Several hosts at once (rest of stage 2).** The project sheet already lists every host (All hosts). Left: a merged sessions list with a "Show sessions" switch per host (today a button that moves the one source), session ids that carry the host and every session action routed to its host, a host picker in New session, each host's GitHub repositories and clone target in the sheet (today the host in use's only), and `ServerRegistry.active` stops being the only source.
2. **The server's own lifecycle, the rest of it (login job done):** `carrier server install|uninstall` (a launchd job: starts at login, restarts after a crash, `--listen tailscale` waits for Tailscale) and the Server page's Startup switch, uptime and details popover exist. Checked with a throwaway job: a crash was restarted, a clean stop stayed stopped. Not checked: a real reboot and the app's switch against the real launchd job. What was left before: `carrier server start|stop|status` exists (detached run, `server.json`, status with the token file and Tailscale; the server starts the sessions service when a remote client asks), and the Server page has the "Connect from another device" group (switch, Tailscale state, address, token, SSH line). Left: the terminal service and a supervising parent process (ADR 0068, step 6), starting the server with the app or at login, how `carrier server` relates to `carrier start`, the uptime on the Server page, and a pairing code instead of copying the token.
3. **Pairing and access:** done for the person's own devices: `carrier server` lets in a Tailscale device that `tailscale whois` says is untagged and of the same user as this Mac, with no token (`ownDeviceCheck`, `src/connection/access/tailscale.ts`), and the app adds a host with no token. Not checked from a second Mac yet. Left: a way in for a device of someone else (a pairing code or Tailscale grants/app capabilities), a standalone server that is its own tailnet device (tagged, `tsnet`) with its own ACLs,  per-client, revocable tokens; a scope for `listDirectory`; Tailscale's IPv6 range; a token a browser client could send.
4. **What still reads this Mac's disk:** `NSOpenPanel` in the Projects page (Change…), the project page (Locate…) and the project icon picker, the engine parts of Settings, the terminal's icons, the files panel; project icon images exist only for the local host; the engine, Health and terminals are local only.
5. **Visual and real-world checks** listed under "Not checked" above, including the sheet's host states drawn from the server's real answers (reachable, old, unauthorized; `gh` missing, signed out or offline; clone progress).
6. **Records:** accept or change ADRs 0068–0071 before the PR leaves draft; the PR still has to go through the epic lane (`sharpen` → `to-spec` → `to-tickets`), and its branch name avoids `feat/` for that reason. Pair that with a release note once it merges.
7. **Open questions for the person:** whether to bring Change… back to the repository list; whether Settings and New session want one subtitle or two; whether This Mac should show a "Stopped" host as choosable in the menu (today it can be chosen and the app starts it).

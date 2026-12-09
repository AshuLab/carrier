# Settings: the Server page

The first row of the [Settings](settings.md) sidebar, alone and with no heading, is the Server: the server of this Mac, the one thing nothing else in the app works without ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
Its tile is the Carrier mark (`BrandLogo.mark`) on the accent, a little bigger than the other rows' tiles, with its name and under it a dot and one line: "Running · 0.26.0", or Stopped, Starting…, Stopping… or Looking… (`ServerBlock`, `serverBlockLine`).
The dot is the state's colour and the line is its word.

For now the server is the sessions service; the engine and the terminals join it when they run under the same server.

## What the page shows

- **Status**: one row, "Carrier Server", with the mark at the left and the state's dot at its corner, the state in words under the name, and at the right the one thing a person can do:
  Stop Server… while it runs, which asks first ("Stop the server?": the sessions that are working on this Mac end, their history is kept, the sessions on other Macs are not touched), Start Server while it is stopped, and a spinner while it starts, stops or is being looked at.
  A Stop that did not work says so in orange under the name.
  While the server's remote connection runs, the line under the name says for how long it has been up and since when ("Running for 3h 12m, since 15:04.", from `startedAt` of `carrier server status --json`), and an ⓘ at the name opens its details in a popover: process, version, where it listens, server id and log (`serverDetailsText`).
  Under it, Sessions says how many are working and how many there are.
- **Startup**: one switch, "Keep the server running" (`ServerStartupGroup`, `ServerShareModel.setStartup`). On, the app runs `carrier server install --listen tailscale:47770` (the loopback when Tailscale is not on this Mac): a launchd job of the user that starts the server at login and again if it crashes, so another device connects without the app open. The row says "On", "On. Waiting for Tailscale to come up before it listens…" while Tailscale is not running, or that the server is not running. Off runs `uninstall` and, if the server was running, starts it again by hand, so turning this off does not end it. Stop (and the sharing switch off) ends the server until the next login or until it is started here; a crash is the only thing launchd restarts.
- **Version**: what the server reports (`hello`'s `version`) and Compatibility, which compares it with the app's number: Compatible when they are the same, "Older than the app. Restart it." when the server is older, "Newer than the app" when it is newer, a dash when either cannot be read (`serverCompatibility`).
  The server is part of the app and updates with it, as the footer says.

The page is about This Mac's server whichever host the app is looking at (the app has no server in use, [ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)): it says whether the one on this Mac runs, and Start starts the one on this Mac.

## Connect from another device

A group of its own, between the status and the version (`ServerShareGroup.swift`, `ServerShareModel.swift`, the rules in `CarrierCore/Settings/ServerShare.swift`, `ServerShareTests`), makes the server of this Mac reachable from another device, which adds it as a remote host ([settings-servers](settings-servers.md)):

- **Allow other devices to connect**: a switch. On, the app runs `carrier server start --listen <address>:47770` (the same command a person types, with the Carrier folder as `CARRIER_HOME`); off, `carrier server stop`. The address is this Mac's Tailscale IPv4 when Tailscale runs (`serverShareListen`), so a device on the tailnet reaches this Mac from anywhere, and else the loopback, which only an SSH tunnel reaches (the row says which: "On, for SSH only"). The server it starts brings up the sessions service when a client asks for it, so the Mac does not need the app open for the remote device to work. A failure is the command's own words under the row; with `carrier` or `node` missing it says to fix Settings › Server.
The group holds only the switch; the warning ("Anyone who gets in can use the sessions of this Mac and see its folders") is in an ⓘ at the row's title, a button that opens it in a popover on a click, as do the longer words of the groups below (`InfoTip`).

While the server is on, three groups follow, in the order to recommend (`ServerTailscaleGroup`, `ServerSSHGroup`, `ServerTokenGroup`; none of them shows while it is off):

- **Tailscale** (marked "Recommended"): one row, with Tailscale's mark on a tile (nine dots drawn in `TailscaleMark`, no image of theirs) and a dot that says how it stands (green connected, orange signed out or stopped, none when it is not installed). Connected, it says "Your own devices need no token" and gives the address another device adds (the Mac's `.ts.net` name and the port, from `tailscale status --json` through `carrier server status --json`) with Copy; a Tailscale that runs while the server listens elsewhere says to turn sharing off and on. Not installed, it invites the person to get one: a free account that joins devices in a private network, with Get Tailscale and Create an account; signed out, Create an account; stopped, it says to turn it on. The ⓘ says a device on the same account connects with no token (the server asks `tailscale whois`) and one shared in from another account needs it.
- **SSH** (for a person with no Tailscale): four rows. **Remote Login** says whether macOS's switch is on (the app asks `launchctl print system/com.openssh.sshd`, which needs no administrator) and has an Open Sharing settings button in both states (`x-apple.systempreferences:com.apple.Sharing-Settings.extension`; primary while it is off, secondary while it is on): turning it on or off from outside Sharing asks an administrator and Full Disk Access for the app, so the switch stays in macOS. With Tailscale running and Remote Login on, the row says Tailscale makes it unnecessary and it can be turned off. **Tunnel** is the line to run on the other device, `ssh -N -L 47771:<where it listens>:47770 <user>@<host>`, with a pop-up for how that device reaches this Mac (its Bonjour name, `Mac-Studio.local`; its address on the local network; and its tailnet name only when Tailscale runs) and Copy; its ⓘ gives the steps (run it and leave it open, the first time it asks to trust the Mac and for its password and prints nothing, type the address and the token in Add Remote Host, test first). **Address to add** is `127.0.0.1:47771` with Copy: the tunnel takes port 47771 on the other device, not the server's 47770, so it does not clash with a Carrier server that device runs itself. **Test command** is `curl -i --oauth2-bearer <token> http://127.0.0.1:47771/info` shown with the token as dots; Copy puts the real one in it (`tokenForCopy`, read from the file only then) and it answers 200 when the tunnel and the token are right.
- **Token**: dots until the eye (`eye` / `eye.slash`) shows it, which reads `server.token` from the Carrier folder (this Mac's own file); Copy copies it without showing it, and it is hidden again when the page goes. It is for SSH and for a device that is not on this Mac's Tailscale account.

The page asks `carrier server status --json` when it opens and every ten seconds; under `--fixture` no process runs and the switch moves a sample.

## How it reads and acts

- `ServerStatusModel` (`Carrier/Features/Settings/ServerStatusModel.swift`) asks the sessions service's socket (`HostProbe`) and, when it answers, lists its sessions.
  The page asks again every three seconds while it is open; the sidebar's row asks when the window opens and when the app comes back to the front; both ask after Start and Stop.
- Start is `SessionsHostStarter.startThisMac`, the start the app already does (with its alert when it cannot).
  Stop sends the service `stop` and waits up to 15 s for its socket to go, as the replacement of an older service does.
- The words and the rules are pure functions in `CarrierCore/Settings/ServerPage.swift` (`serverStatus`, `serverBlockLine`, `serverStatusDetail`, `serverCompatibility`, ...), tested in `ServerPageTests` in both languages; the view is `ServerTab.swift`.
- The Settings search finds the page and its rows (`SettingsIndex`: `server.status.server`, `.sessions`, `.connection`, `server.version.installed`, `.compatibility`).

## What the app chooses

The last two groups of the page are the app's, not the server's: what the app chooses about starting and stopping This Mac's server and the programs it runs ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).
They are here, with the Server tile, because the tile is where the app starts and stops that server, and they were the Engine page's before.
Its Starting and stopping group (`CarrierCore/Settings/Engine/EnginePage.swift`, `engineGroups` filtered by `EngineGroup.isTheApps`, drawn by `EngineTabView(theApps: true)`, tested in `EnginePageTests`) has "Start Carrier when the app opens" (`engine.startOnOpen`) and "Ask before stopping Carrier" (`stop.confirm`, on by default).
`stop.confirm` is read by the menu's Stop Carrier (`MenuControls.stopCarrier`, only when stopping would interrupt epics that are running); the Stop Server… of this page always asks and does not read it.
Its Programs group (`engineGroups`, also in `EnginePage.swift`, with `EnginePrograms` as the paths and versions it is given, tested in `EnginePageTests`; the versions are what `carrier --version` and `node --version` print, read by `Carrier/Platform/ProgramVersions.swift` when the group is drawn, a program changes or a detection ends, through `shortRun` in `Carrier/Platform/ProcessRun.swift`, also used by the sessions service's version check; "Reading version…" while they run, and a problem when one does not answer or nothing runs at the `carrier` path) shows `carrier` with its path and version, `node` the same, and the `PATH` the engine and the sessions service run with (read only; "Not found" in place of a path), then "Look for the tools again" with the button Detect.
"Use another…" on the `carrier` row opens a file picker; while one is set the row says it is the person's own and offers "Use the Homebrew one".
The app finds `carrier` by itself (`carrierPath`): the one chosen with "Use another…" when it is set (a path as typed, `~` expanded; one ending in `.ts` or `.js` runs under `node`), else the Homebrew one when it is executable (`/opt/homebrew/bin/carrier`, or `/usr/local/bin/carrier` in the Intel app), else it is missing.
On the first launch (nothing saved in user defaults) the app asks the user's shell once, `zsh -ilc` with markers around what it prints and a 10 second limit, for `node` and the `PATH`, without asking the person; Detect repeats the run.
With saved values the shell is started again only when the person presses Detect, or when a start of the engine or the sessions service ends with `spawn <tool> ENOENT` in its log (a folder added to the PATH after the app asked, such as pnpm's): the start is then tried once more with what the shell says now, and the alert says the tool is not on the PATH of the shell either when that was not it.
The `PATH` the engine will get is the detected one (the system's when the shell gave none) with node's directory first and Homebrew's `bin` (`/opt/homebrew/bin`, or `/usr/local/bin` in the Intel app) at the end when it is not in it.
A banner at the top of this page and of Health says what Start Carrier lacks, or that it is looking for it, and is not shown when all is found; when something is missing it says to use "Use another…" and then Detect under Programs on this page, and its own button is Detect; the banner's model is `CarrierCore/Settings/Engine/EngineTab.swift`.

## Not yet

The uptime, a pairing code instead of copying the token, and a server that is more than the sessions service (a terminal service) wait for the parent process that supervises its children ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
The Remote Hosts page chooses no server for the app: every host added stays connected.

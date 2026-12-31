# Settings: the Server page

The first row of the [Settings](settings.md) sidebar, alone and with no heading, is the Server: the server of this Mac, the one thing nothing else in the app works without ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
Its tile is the Carrier mark (`BrandLogo.mark`) on the accent, a little bigger than the other rows' tiles, with its name and under it a dot and one line: "Running · 0.26.0", or Stopped, Starting…, Stopping… or Looking… (`ServerBlock`, `serverBlockLine`).
The dot is the state's colour and the line is its word.

For now the server is the sessions service; the engine and the terminals join it when they run under the same server.

## What the page shows

- **Status**: one row, "Carrier Server", with the mark at the left and the state's dot at its corner, the state and version under the name (`serverStatusLine`: e.g. "Running · Version 0.32.0"; a server older or newer than the app says so, and an older one says to stop and start it), and at the right the one thing a person can do:
  Stop Server… while it runs, which asks first ("Stop the server?": the sessions that are working on this Mac end, their history is kept, the sessions on other machines are not touched), Start Server while it is stopped, and a spinner while it starts, stops or is being looked at.
  A Stop that did not work says so in orange under the name.
  While it runs, the line under the name also says for how long the sessions service has been up and since when ("Running for 3h 12m, since 15:04", with the day when it started on another one; from `startedAt` of its hello, so a Stop and Start resets it).
  While the server's remote connection runs, an ⓘ at the name opens its details in a popover: process, version, where it listens, server id and log (`serverDetailsText`).
- **Startup**: two switches for This Mac's server (`ServerStartupGroup`): "Start the server when the app opens" (`server.startOnOpen`, on by default), and "Keep the server running" (`ServerShareModel.setStartup`).
  With "Keep the server running" on, the app runs `carrier server install --listen tailscale:47770` (the loopback when Tailscale is not on this Mac): a launchd job of the user that starts the server at login and again if it crashes, so another device connects without the app open.
  The row says when it starts, "Waiting for Tailscale to be running…" while Tailscale is not, or that the server is not running and where its log is. A change that fails says why at this row.
  Off runs `uninstall` and, if the server was running, starts it again by hand, so turning this off does not end it.
  The remote connection is its own process and outlives the app, so it is kept on the installed version by the app: when it runs older (`carrier server status` says its version) and no session is working, the app turns it off and on again where the switch here would start it (a step that fails is in the log), at the first check of a launch and when Start follows a Stop here (`SessionsHostStarter.replaceRemoteServerIfOlder`, `ServerShareModel.restartIfOlder`, the rule is `hostReplacement`'s).
  Stop (and the sharing switch off) ends the server until the next login or until it is started here; a crash is the only thing launchd restarts.
- **Programs**: a navigation row at the bottom of Server (`NavigationRow(id: "programs", ...)`), showing a summary of the detected tools (`serverProgramsRowSummary`; Node.js is named in it only for a script `carrier`) and a `StatusChip`, which pushes into the **Programs** sub-screen (`ServerProgramsView`) inside Server (`place.path == ["programs"]`) without adding a sidebar item.

The groups follow the order of use: Status, Startup, Connect from another device, With Tailscale, Without Tailscale, Network, Programs.
What is not needed at each visit is a screen of its own, pushed inside Server without a sidebar item (`ServerScreen`: `mobile`, `ssh`, `devices`, `map`, `programs`, the word in `place.path`).

The page is about This Mac's server whichever host the app is looking at (the app has no server in use, [ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)): it says whether the one on this Mac runs, and Start starts the one on this Mac.

## Connect from another device

A group of its own, after Startup (`ServerShareGroup.swift`, `ServerShareModel.swift`, the rules in `CarrierCore/Settings/ServerShare.swift`, `ServerShareTests`), makes the server of this Mac reachable from another device, which adds it as a remote host ([settings-servers](settings-servers.md)):

- **Allow other devices to connect**: a switch. On, the app runs `carrier server start --listen <address>:47770` (the same command a person types, with the Carrier folder as `CARRIER_HOME`); off, `carrier server stop`. The address is this Mac's Tailscale IPv4 when Tailscale runs (`serverShareListen`), so a device on the tailnet reaches this Mac from anywhere, and else the loopback, which only an SSH tunnel reaches (the row says which). The server it starts brings up the sessions service when a client asks for it, so the Mac does not need the app open for the remote device to work. A failure is the command's own words under the row; with `carrier` (or the `node` a script `carrier` needs) missing the switch is off limits and the row says to fix it under Programs.
The group holds only the switch; the warning ("Whoever connects can use the sessions of this Mac and see its folders") is in an ⓘ at the row's title, a button that opens it in a popover on a click, as do the longer words of the groups below (`InfoTip`).

While the server is on, two groups follow, in the order to recommend; neither shows while it is off, and a screen of theirs opened from the search then offers the switch:

- **With Tailscale** (marked "Recommended", `ServerTailscaleGroup`): the row of Tailscale and, under it, **Mobile device**, which opens the server code's screen. The first row is with Tailscale's mark on a tile (nine dots drawn in `TailscaleMark`, no image of theirs) and a dot that says how it stands (green connected, orange signed out or stopped, none when it is not installed). Connected, it says to add the address in Add Remote Host and that own devices need no token, and gives that address (the Mac's `.ts.net` name and the port, from `tailscale status --json` through `carrier server status --json`) with Copy; a Tailscale that runs while the server listens elsewhere says which switch to turn off and on ("Keep the server running" when its job is installed, else the sharing one). Not installed, it invites the person to get one: a free account that joins devices in a private network, with Get Tailscale and Create an account; signed out, Create an account; stopped, it says to turn it on. The ⓘ says a device on the same account connects with no token (the server asks `tailscale whois`) and one shared in from another account needs it.
- **Mobile device** (a screen): when the server listens where a phone reaches it (the Tailscale address), three rows (`ServerCodeView`, `ServerCode`, `serverCodeImage`; `ServerCodeTests`, `ServerCodeImageTests`).
  The first says to scan the code with Carrier on the iPhone and shows the QR, black on a white tile in either appearance, so a camera reads it; the second is the link it holds, with Copy; the third is **Include the token**, a switch that is off every time the page opens.
  Turning it on reads `server.token` and puts the token in both the QR and the link, for a device that is not on this Mac's Tailscale account; the page says whoever scans it can use the server.
  Turning it off, or leaving the page, takes it out again.
  A server that listens only on this Mac has no code: the row says a phone cannot reach it and to turn Tailscale on.
  The link's form is the contract fixture `server-code.json`, written by `server-status.test.ts` and parsed in `CarrierCore`; `carrier server status` prints the same code in the terminal.
- **Without Tailscale**: one row, **Over SSH**, which opens a screen (`ServerSSHView`) with two groups: "Set up the tunnel", four numbered steps, the token last, and "Test". **Remote Login** says whether macOS's switch is on (the app asks `launchctl print system/com.openssh.sshd`, which needs no administrator) and has an Open Sharing settings button in both states (`x-apple.systempreferences:com.apple.Sharing-Settings.extension`; primary while it is off, secondary while it is on): turning it on or off from outside Sharing asks an administrator and Full Disk Access for the app, so the switch stays in macOS. With Tailscale running and Remote Login on, the row says Tailscale makes it unnecessary and it can be turned off. **Tunnel command for the other device** is the line to run on the other device, `ssh -N -L 47771:<where it listens>:47770 <user>@<host>`, with a pop-up for how that device reaches this Mac (its Bonjour name, `Mac-Studio.local`; its address on the local network; and its tailnet name only when Tailscale runs) and Copy; its ⓘ gives the steps (run it and leave it open, the first time it asks to trust the Mac and for its password and prints nothing, type the address and the token in Add Remote Host, test first). **Address to add** is `127.0.0.1:47771` with Copy: the tunnel takes port 47771 on the other device, not the server's 47770, so it does not clash with a Carrier server that device runs itself. **Test the tunnel** is `curl -i --oauth2-bearer <token> http://127.0.0.1:47771/info` shown with the token as dots; Copy puts the real one in it (`tokenForCopy`, read from the file only then) and it answers 200 when the tunnel and the token are right.
- **Access token** (`ServerTokenRow`, in Over SSH and in Devices): dots until the eye (`eye` / `eye.slash`) shows it, which reads `server.token` from the Carrier folder (this Mac's own file); Copy copies it without showing it, and it is hidden again when the page goes. It is for SSH and for a device that is not on this Mac's Tailscale account.

The page asks `carrier server status --json` when it opens and every ten seconds, and every three while Devices or the map is open; under `--fixture` no process runs, sharing starts on and the switch, Block, Allow and Regenerate move a sample.

## Devices

A screen of the **Network** group (`ServerDevicesView`, words and rules in `CarrierCore/Settings/ServerDevices.swift`, `ServerDevicesTests`), there while sharing is on or a device is blocked.
It shows what `carrier server status --json` says of the devices ([ADR 0109](../adr/server/0109-a-device-is-blocked-by-a-list-on-the-servers-machine-and-the-token-can-be-renewed.md)):

- **Connected now** and **seen lately** (the last seven days, since a phone lets its connection go when its app goes to the background): the device's name, whether it gets in with your Tailscale account or the token, and since when.
  Block… asks first, then runs `carrier server block`; for a device that has the token the question says it could still come in through an SSH tunnel, and to regenerate the token.
  Every device behind an SSH tunnel reads as one "SSH tunnel" with no Block, because the server cannot tell them apart.
- **Blocked**: Allow lets the device back in at once (`carrier server allow`).
- **Access token**: the same row as in Over SSH, with Regenerate…, which asks first and runs `carrier server new-token`: whoever came in with the old token is disconnected, the devices of your Tailscale account are not.

A command that fails says why under the group; a server too old to list its devices, or a list of blocked ones that cannot be read, says so there too.

## Network map

The other screen of the Network group, always there (`NetworkMapView`; what goes where is `NetworkMap` and `NetworkMapLayout` in `CarrierCore/Settings/NetworkMap.swift`, `NetworkMapTests`).
This Mac is in the middle, who uses it at the left, the remote hosts it uses at the right, and the machines that do both under it, drawn once with two lines.
A line goes from who connects (an empty ring) to who accepts (a full dot), in one color for each direction, because access is one way; `FlowLines` moves dots along the lines while the window is seen and Reduce Motion is off.
A device is taken for the same machine as a host by its Tailscale name or address, so never through an SSH tunnel.
A host has its icon and color of the sidebar and what goes on in it ("2 working · 1 needs you"); what needs the person goes first in its column, and a long column ends in "+N more".
Pressing a machine dims the rest and says under the map who sees and drives whose sessions, how each reaches the other, and Block, Allow or Open Remote Hosts; pressing it again goes back to this Mac.
The map says only what this Mac knows, never what other machines do among themselves.

## How it reads and acts

- `ServerStatusModel` (`Carrier/Features/Settings/ServerStatusModel.swift`) asks the sessions service's socket (`HostProbe`) and, when it answers, lists its sessions.
  The page asks again every three seconds while someone can see it (not with the window closed, minimized or covered); the sidebar's row asks when the window opens and when the app comes back to the front; both ask after Start and Stop.
- Start is `SessionsHostStarter.startThisMac`, the start the app already does (with its alert when it cannot).
  Stop sends the service `stop` and waits up to 15 s for its socket to go, as the replacement of an older service does.
- The words and the rules are pure functions in `CarrierCore/Settings/ServerPage.swift` (`serverStatus`, `serverBlockLine`, `serverStatusDetail`, `serverCompatibility`, ...), tested in `ServerPageTests` in both languages; the view is `ServerTab.swift`.
- The Settings search finds the page, its rows, and the Programs sub-screen (`SettingsIndex`: `server.status.server`, `server.startup.serverStartOnOpen`, `server.startup.startup-switch`, `server.programs`, the screens `mobile`, `ssh` and `devices`, and under `path: ["programs"]`: `carrier`, `node`, `git`, `gh`, `path`).

## What the app chooses

The Startup group's first switch ("Start this Mac's server when the app opens") and the **Programs** sub-screen (`ServerProgramsView`) are the app's own choices for This Mac's server ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)).
Fleet's starting and stopping switches ("Start Fleet when the app opens" and "Ask before stopping Fleet", `fleetStartingRows`) live at the top of Fleet › Behavior (`BehaviorTab.swift`).
`stop.confirm` is read by the menu's Stop Carrier (`MenuControls.stopCarrier`, only when agents are working); the Stop Server… of this page always asks and does not read it.
The **Programs** sub-screen (`ServerProgramsView`, sharing the row style and `OnboardingTools` probes of Onboarding Step 3) shows `carrier` (with `Use another…`, its path, source, and `Ready` / `Not found` chip), `node` (`nodeProgramRow`, only while the `carrier` in use is a `.ts` or `.js` script the person chose, with its path, version and a `Ready` / `Not installed` / `Needs attention` chip), `git`, and `GitHub CLI` (`OnboardingToolRowView` with icons and fix commands when missing), a `Check again` button below (`CheckAgainButton`), and `PATH` under **Environment**.
"Use another…" on the `carrier` row opens a file picker; while one is set the row says it is the person's own and offers to go back to the one the app finds by itself: "Use the one inside the app" when the app has an engine inside, else "Use the Homebrew one".
The app finds `carrier` by itself (`carrierPath`): the one chosen with "Use another…" when it is set (a path as typed, `~` expanded; one ending in `.ts` or `.js` runs under `node`), else the engine inside the app (`Contents/Resources/engine/carrier`, one executable that needs no Node.js; a release build always has it, a dev build only when made with `CARRIER_EMBED_ENGINE=1`), else the Homebrew one when it is executable (`/opt/homebrew/bin/carrier`, or `/usr/local/bin/carrier` in the Intel app), else it is missing ([lifecycle](lifecycle.md#which-carrier-runs-and-under-which-node)).
The banner at the top of the page says what is missing: `carrier` (the app has no engine inside), or the Node.js a script `carrier` runs on.
On the first launch (nothing saved in user defaults) the app asks the user's shell once, `zsh -ilc` with markers around what it prints and a 10 second limit, for the `PATH` and `node` (which only a script `carrier` or an agent installed with npm uses), without asking the person; Check again repeats the run.
With saved values the shell is started again only when the person presses Check again, or when a start of the engine or the sessions service ends with `spawn <tool> ENOENT` in its log (a folder added to the PATH after the app asked, such as pnpm's): the start is then tried once more with what the shell says now, and the alert says the tool is not on the PATH of the shell either when that was not it.
The `PATH` the engine will get is the detected one (the system's when the shell gave none) with the directory of `node` first when one was found and Homebrew's `bin` (`/opt/homebrew/bin`, or `/usr/local/bin` in the Intel app) at the end when it is not in it.
A banner at the top of this page says what Start Carrier lacks, or that it is looking for it, and is not shown when all is found; when something is missing it says what to install or choose, and its own button is Check again; the banner's model is `CarrierCore/Settings/Engine/EngineTab.swift`.

## Not yet

A pairing code instead of copying the token, and a server that is more than the sessions service (a terminal service) wait for the parent process that supervises its children ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
The Remote Hosts page chooses no server for the app: every host added stays connected.

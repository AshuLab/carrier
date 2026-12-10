# Settings: the Remote Hosts page

[Settings](settings.md) has a Remote Hosts page (it was called Servers), alone with no heading right under the Server tile, where a person adds the server of another Mac, sees whether it answers, and views, edits or removes it ([ADR 0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md)).
A server is a `carrier server` running on another Mac. The page is only the connection flow: This Mac is not in it (it is the [Server page](settings-server.md)'s), and nothing on it chooses a host for the app, which has no server in use ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)): every host that was added is connected and its sessions are in the sidebar ([sessions](sessions.md#the-host-connections)). The list has no mark of a host being used, and editing or removing a host touches only its own connection. New session takes the host of what is selected or the last one used and can be pointed at any connected host in its sheet ([new session](new-session.md#the-host-of-the-draft)), while Add project is This Mac's only.

## What the page does

- **Hosts**: one row per server added, in the order it was added.
  A row has the server's icon at the left (the Carrier mark unless the person chose another, `HostIcon`) with the state's dot at its corner, the name, one line of its state (`remoteHostRows`, `HostReach`, `HostState`) and a secondary **View** button; a spinner sits beside it while the server is being looked at.
  The line is the state in a word, the address as the app uses it (so the scheme can be read) and the version when it said one:
  - **Connected** (green): "Connected · ws://100.101.102.103:47770 · 0.27.0".
  - **Checking…**: until the server has answered or timed out.
  - **Cannot reach it** (red): it did not answer (asleep, not running, Tailscale down on one side).
  - **Did not accept this Mac** (orange): the gateway answered 401: this Mac is not an own device of the server's Tailscale account and has no token, or a wrong one.
  - **Connected, a different Carrier version** (orange): its hello says a protocol or a version that is not the app's. It is the one state for any such host, whatever it lacks; the app checks it once, from the hello, and never request by request.
  - **Connected, sessions service not running** (orange): the gateway answered 503 for the sessions service.
  A state that needs doing is drawn as the row's orange line and has an ⓘ beside the name that says what to do (`serversHelp*`).
  The page asks nothing itself: what each server answered is its host connection's (`HostConnections`, [ADR 0075](../adr/server/0075-the-app-keeps-a-connection-to-every-host-at-once.md)), which reads the server's sessions all the time (when the server says something changed, with a slow safety read), with the server id from `GET /info` read each time it connects (`RemoteHostsModel` only gathers them for the page); a server that does not answer is a state of its row, not an error.
  With no server added the group is an empty state: a globe on a tile, "No remote hosts yet", what the page is for (a host of your own Tailscale account needs only its address, no token; without Tailscale, an SSH tunnel and the token), the Add Remote Host… button and an ⓘ with the three steps on the other Mac.
- **Add Remote Host…** (Primary, below the list; in the empty state, inside it).
- **View** opens a sheet like the Add one (580 pt, `HostSheet`):
  a header (the tile with its dot, the name, the state and address), one line of what to do when the server is not connected, a **Connection** card (Status, Version and Server id, read only), a **Health** section (below), a **Host details** card (Address, Name, Token (optional) and Icon, as in Add, and a last row, **Notify me about this host**, a switch that is on by default: "Banners, reminders, the Dock badge and the menu bar dot. Hiding it in the sidebar does not turn this off.") and a footer with **Remove…** (a red secondary button, at the left), Check again, Cancel and Save (Primary).
  The **Health** section is that host's doctor, read only (Settings has no host choice, [ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md), so the Health page stays This Mac's):
  a row with one line (what the doctor does and that it uses GitHub and can take up to two minutes) and a **Check health** button, which asks that host and only when pressed.
  Under it the checks are drawn as the [Health page](settings-health.md) draws them (cards with a green, yellow or orange mark, the detail and the fix as text, with no button to run it, because a fix runs a command on This Mac and this is another host's), and the row's title becomes the summary ("2 checks failed", else "1 check warns", else "All 3 checks passed").
  Before the press it says "Not checked yet."; while the host runs it, "Running carrier doctor…" (the app waits up to 135 s, the host stops at 120 s); a host that does not answer, has no `engine.json` (`doctor.notSetUp`), stopped its doctor (`doctor.timedOut`) or sends no checks is one grey "Could not check: …" card in the host's words, and a config it refuses (`doctor.configInvalid`) says "Carrier refuses the config: …".
  The result lives in the sheet (`HostConnections.doctor(for:)` makes a store for it): closing it forgets it, nothing is cached and the sidebar has no badge for a remote host. A host shown only here as a duplicate can be checked too.
  The Token row says "Saved in the Keychain" when there is one and is never filled in: a token typed replaces the one kept, and left empty keeps it (`ServerRegistry.update`). When the server did not accept this Mac the row is orange ("Needed by this server") and asks to paste the token.
  Remove… asks in the footer itself: "Remove {name}? Its token is deleted from the Keychain." with Keep and a red Remove; removing a host touches only its connection (its sessions leave the sidebar and its token goes).
  The switch is the host's mute (`notify.mutedHosts`, [settings-app](settings-app.md#a-hosts-mute)): off means no banner, reminder, Dock badge count or menu bar dot for its sessions, which stay in the sidebar; it is read when the sheet opens and written by Save with the rest (Cancel leaves it), through `AppPreferences.setMuted`, so it works only for a host the app has. The same switch is "Mute notifications" in the host header's ⋯ menu in the sidebar; the Add sheet has no such row, a host added notifies.
Save writes the changes (the same checks as Add, `serverAddProblem`), and the server's connection takes the new address or token by itself and reads it again; Check again asks the server now (`HostConnection.check`), showing it as being read meanwhile.
- **Add Remote Host…**: opens a compact sheet, 580 pt wide and as tall as its content (its fields 300 pt wide, so a long address fits) (`AddRemoteHostSheet`).
  A header has the Carrier mark on a tile, the title and one line; under it a "Host details" card with four rows: Address, Name, Token and Icon; under the card one line (how to fill it, or "Checking {host}…", or the problem); Cancel and one Primary, Add, at the bottom.
  Add is off until the address is filled and while the server is being checked. The token is optional: left empty, the app sends none, and a server of the same Tailscale account lets this Mac in anyway.
  The address is what is typed (`mac-casa.tail1234.ts.net`, `100.101.102.103:47770`, `wss://host`): without a scheme it is `ws://`, and without a port it is 47770.
  A plain `ws://` address has to be on Tailscale (100.64.0.0/10, `fd7a:115c:a1e0::/48` or a `.ts.net` name) or loopback; anything else needs `wss://`, since the token would otherwise travel in the clear (`serverURL`).
  The name may be left empty (its field says "Same as the address"): the server is then called by its host (at most 100 characters).
  The token (optional) is a `SecureField`, goes to the Keychain through `ServerRegistry.add` and is never shown again, written to `servers.json` or logged.
  The icon is chosen in a pop-up with the Carrier mark first (the default) and Desktop, Server, Home, Cloud, Chip, Drive and Terminal after it (`HostIcon`).
  Add first checks the server: it opens its sessions service with the token and reads its hello (`RemoteHostsModel.verify`), and only a server that answered is kept.
  What is wrong is one orange line (`ProblemLine`) under the card, in words: a name that is too long, an address that does not read, a plain `ws://` address that is not Tailscale or loopback (`serverAddProblem`), the server's own refusal (a wrong token), a server that cannot be reached (`serverCheckProblem`), or the Keychain refusing the token (the server is then not added).
  The line goes away when a field changes.
  A server that was added is connected at once and its sessions show in the sidebar; the project sheet's host select has the same Add Remote Host… ([projects](projects.md), `AddProjectHost.swift`).
- A server that is the same one as This Mac, or as a host added before it (the server says its id, and This Mac added by its Tailscale address says This Mac's), is connected and listed here, and its row begins "Same server as This Mac" or "Same server as <name>" (`remoteHostRows(sameAs:)`).
  The app shows it nowhere else (the sidebar, the projects, the New session host choices, the notifications), so removing it changes nothing but this row.
- The Settings search finds the page and its group (`SettingsIndex`: `servers.hosts`).

The registry is `ServerRegistry.shared`, which the app points at `servers.json` and the Keychain at launch; under `--fixture` and `--selftest` it stays in memory, so the page works there and keeps nothing.

## Where it lives in the code

- `CarrierCore/Settings/ServersPage.swift`: `remoteHostRows(records:reach:appVersion:sameAs:)` (the page's rows: words, dot, what to do), `hostReach(failedWith:)` (a failed look into a state), `serverRows(...)` (the project sheet's host menu) and `serverAddProblem(_:)` (a `ServerProblem`, or any other error as the Keychain's, into words), tested in `ServersPageTests` in both languages.
- `CarrierCore/Server/ServerRegistry.swift` and `ServerAddress.swift`: what is kept and the rules for what is typed; `Carrier/Platform/KeychainTokenStore.swift`: the Keychain.
- `Carrier/Features/Settings/ServersTab.swift`: the page, thin; `AddRemoteHostSheet.swift` and `HostSheet.swift`: the Add and View sheets (the View sheet has the notify switch; `HostSheetMuteTests` reads its source); `RemoteHostsModel.swift`: whether each server answers and its id, from the host connections (`CarrierCore/Server/HostConnection.swift`, `HostConnections.swift`); `ServerTile.swift`: the mark and dot of a row; `SettingsPage.servers` (`CarrierCore/Settings/SettingsPage.swift`, the sidebar tile in `SettingsSidebar.swift`, the dispatch in `SettingsPages.swift`).
- Its words are the `servers*` copy keys and `settingsPageServers*`.

What a person chooses about a host here and in the sidebar is the app's own, not the host's, and none of it is sent to the host (ADR 0080):
its mute (the View sheet's "Notify me about this host" and the host header's ⋯ menu, `notify.mutedHosts`), whether it is hidden (the host header's ⋯ menu, `sidebar.hiddenHosts`) and its color and icon (Change Icon & Color… in the host header, and the icon in the Add and View sheets).
That is why they stay on this page and in the sidebar, and not on a page of the server.
The page is the app's own list, placed under the Server tile because it is where the server's other hosts are: it is above the sidebar's divider, with the server's side.

The sessions of every host are in the sidebar, grouped by host ([sessions](sessions.md), [ADR 0078](../adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md)); a host's icon here is the one its header shows, and its color is chosen there. What is left (a host picker in New session, Settings per host) is in [the hand-off](../specs/server-front-door.md).

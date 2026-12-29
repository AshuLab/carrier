# Settings: the Remote Hosts page

[Settings](settings.md) has a Remote Hosts page (it was called Servers), alone with no heading right under the Server tile, where a person adds the server of another Mac, sees whether it answers, and views, edits or removes it ([ADR 0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md)).
A server is a `carrier server` running on another Mac. The page is only the connection flow: This Mac is not in it (it is the [Server page](settings-server.md)'s), and nothing on it chooses a host for the app, which has no server in use ([ADR 0080](../adr/server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)): every host that was added is connected and its sessions are in the sidebar ([sessions](sessions.md#the-host-connections)). The list has no mark of a host being used, and editing or removing a host touches only its own connection. New session takes the host of what is selected or the last one used and can be pointed at any connected host in its sheet ([new session](new-session.md#the-host-of-the-draft)), while Add project is This Mac's only.

## What the page does

- **Hosts**: one row per server added, in the order it was added.
  A row has the server's icon at the left (the Carrier mark unless the person chose another, `HostIcon`) with the state's dot at its corner, the name, one line of its state (`remoteHostRows`, `HostReach`, `HostState`) and a chevron: the row is a `NavigationRow` that opens the host's sheet. A spinner sits before the chevron while the server is being looked at.
  The line is the state in a word, the address as the app uses it (so the scheme can be read) and the version when it said one:
  - **Connected** (green): "Connected · ws://100.101.102.103:47770 · 0.27.0".
  - **Checking…**: until the server has answered or timed out.
  - **Not answering** (red): it did not answer (asleep, not running, Tailscale down on one side).
  - **Did not accept this Mac** (orange): the gateway answered 401: this Mac is not an own device of the server's Tailscale account and has no token, or a wrong one.
  - **This server blocked this device** (red): the gateway answered 403 and said it is because the person at that machine blocked this Mac; its sheet says to press Allow there, in Settings › Server › Devices.
  - **Connected, a different Carrier version** (orange): its hello says a protocol or a version that is not the app's. It is the one state for any such host, whatever it lacks; the app checks it once, from the hello, and never request by request.
  - **Connected, sessions not running** (orange): the gateway answered 503 for the sessions service.
  A state that needs doing is drawn as the row's orange line, and the host's sheet says what to do in an alert at its top (`serversHelp*`).
  The page asks nothing itself: what each server answered is its host connection's (`HostConnections`, [ADR 0075](../adr/server/0075-the-app-keeps-a-connection-to-every-host-at-once.md)), which reads the server's sessions all the time (when the server says something changed, with a slow safety read), with the server id from `GET /info` read each time it connects (what makes a host "the same server"); a server that does not answer is a state of its row, not an error.
  With no server added the group is an `EmptyStateView`: a globe on a tile, "No remote hosts yet", what the page is for (the address, and the token when it is not on your Tailscale account) and the Add Remote Host… button. The group's footer, in both states, says where the address is: Settings › Server on that machine.
- **Add Remote Host…** (Primary, below the list; in the empty state, inside it).
- A row opens a sheet like the Add one (580 pt, `HostSheet`):
  a header (the tile with its dot, the name, the state and address), an `AlertView` of what to do when the server is not connected, a **Host details** group (Address, Name, Token (optional) and Icon, as in Add, and a last row, **Notify me about this host**, a switch that is on by default: "Banners, reminders, the Dock badge and the menu bar dot. Hiding it in the sidebar does not turn this off.") and a footer with **Remove…** (a red secondary button, at the left), `CheckAgainButton`, Cancel and Save (Primary).
  The Token row says "Saved in the Keychain" when there is one (its field then says "Type to replace it") and is never filled in: a token typed replaces the one kept, and left empty keeps it (`ServerRegistry.update`). When the server did not accept this Mac the row is orange ("Needed by this server") and asks to paste the token.
  Remove… asks in the footer itself: "Remove {name}? Its sessions leave the sidebar, its token is deleted and your other hosts can no longer use it." with Keep and a red Remove; removing a host drops its connection (its sessions leave the sidebar and its token goes) and takes back the [permissions to use it](#who-may-use-a-host).
  The switch is the host's mute (`notify.mutedHosts`, [settings-app](settings-app.md#a-hosts-mute)): off means no banner, reminder, Dock badge count or menu bar dot for its sessions, which stay in the sidebar; it is read when the sheet opens and written by Save with the rest (Cancel leaves it), through `AppPreferences.setMuted`, so it works only for a host the app has. The same switch is "Mute notifications" in the host header's ⋯ menu in the sidebar; the Add sheet has no such row, a host added notifies.
Save writes the changes (the same checks as Add, `serverAddProblem`), and the server's connection takes the new address or token by itself and reads it again; Check again asks the server now (`HostConnection.check`), showing it as being read meanwhile.
- **Add Remote Host…**: opens a compact sheet, 580 pt wide and as tall as its content (its fields 300 pt wide, so a long address fits) (`AddRemoteHostSheet`).
  A header has the Carrier mark on a tile, the title and one line; under it a "Host details" group with four rows: Address ("Shown in Settings › Server there"), Name, Token ("Optional with Tailscale") and Icon; under the group one line, only while it checks ("Checking {host}…") or when something is wrong; Cancel and one Primary, Add, at the bottom.
  Add is off until the address is filled and while the server is being checked. The token is optional: left empty, the app sends none, and a server of the same Tailscale account lets this Mac in anyway.
  The address is what is typed (`mac-casa.tail1234.ts.net`, `100.101.102.103:47770`, `wss://host`): without a scheme it is `ws://`, and without a port it is 47770.
  A plain `ws://` address has to be on Tailscale (100.64.0.0/10, `fd7a:115c:a1e0::/48` or a `.ts.net` name) or loopback; anything else needs `wss://`, since the token would otherwise travel in the clear (`serverURL`).
  The name may be left empty (its field says "From the address"): the server is then called by its host, or by the machine's own label when it is a `.ts.net` name (at most 100 characters).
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

## Who may use a host

A server may use another host only after the person allows it, by naming the host with `@` ([ADR 0125](../adr/server/0125-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).
The host's sheet lists them in a last group, **Hosts whose agents may use it**, This Mac included, each with Remove, which needs no Save: that server's agents are refused the host from their next call.
The group asks every other server each time it shows:

- "Asking your hosts…" with a spinner until all of them answered or timed out.
- "No host may use it", with how one is allowed.
- Under the group, "Could not ask {servers}." for those that did not answer; with none of the others allowed its row says "None of those that answered may use it".
- A Remove that the server did not take leaves the row, with "{server} did not answer, so it can still use {host}." under the group.

A server that takes no allowed hosts was never given one, so it is in neither list, and a host that never said its server id has no group.
The app keeps that id with the host's record as soon as the host says it, so a host that is down at launch is still known by it.

Removing a host takes it out of the app at once and then asks every other server to forget it, so a server that is down never holds it up.
Those that did not answer are named in an alert on the page, "{host} was removed": they keep whatever permission they had.
Hosts removed one after the other have an alert each.
A host that stays linked under another entry (the same server at another address) keeps its permissions.
The iPhone does the same from a host's page ([iPhone](../ios/servers.md#remote-hosts)).

## Where it lives in the code

- `CarrierCore/Settings/ServersPage.swift`: `remoteHostRows(records:reach:appVersion:sameAs:)` (the page's rows: words, dot, what to do), `hostReach(failedWith:)` (a failed look into a state), `serverRows(...)` (the project sheet's host menu) and `serverAddProblem(_:)` (a `ServerProblem`, or any other error as the Keychain's, into words), tested in `ServersPageTests` in both languages.
- `CarrierCore/Server/HostUsers.swift`: who may use a host, removing a permission and removing a host with its permissions (`HostUsersTests`); `CarrierUI/Cards/HostUsersGroup.swift`: the group, the Mac's and the iPhone's.
- `CarrierCore/Server/ServerRegistry.swift` and `ServerAddress.swift`: what is kept and the rules for what is typed; `CarrierCore/Server/KeychainTokenStore.swift`: the Keychain, which the iPhone uses too.
- `Carrier/Features/Settings/ServersTab.swift`: the page, thin; `AddRemoteHostSheet.swift` and `HostSheet.swift`: the Add and View sheets (the View sheet has the notify switch; `HostSheetMuteTests` reads its source); `RemoteHostsModel.swift`: whether each server answers and its id, from the host connections (`CarrierCore/Server/HostConnection.swift`, `HostConnections.swift`); `ServerTile.swift`: the mark and dot of a row; `SettingsPage.servers` (`CarrierCore/Settings/SettingsPage.swift`, the sidebar tile in `SettingsSidebar.swift`, the dispatch in `SettingsPages.swift`).
- Its words are the `servers*` copy keys and `settingsPageServers*`.

What a person chooses about a host here and in the sidebar is the app's own, not the host's, and none of it is sent to the host (ADR 0080):
its mute (the View sheet's "Notify me about this host" and the host header's ⋯ menu, `notify.mutedHosts`), whether it is hidden (the host header's ⋯ menu, `sidebar.hiddenHosts`) and its color and icon (Change Icon & Color… in the host header, and the icon in the Add and View sheets).
That is why they stay on this page and in the sidebar, and not on a page of the server.
The page is the app's own list, placed under the Server tile because it is where the server's other hosts are: it is above the sidebar's divider, with the server's side.

The sessions of every host are in the sidebar, grouped by host ([sessions](sessions.md), [ADR 0078](../adr/server/0078-the-sidebar-shows-the-sessions-of-every-host.md)); a host's icon here is the one its header shows, and its color is chosen there. What is left (a host picker in New session, Settings per host) is in [the hand-off](../specs/server-front-door.md).

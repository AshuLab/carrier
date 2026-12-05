# Settings: the Remote Hosts page

The System group of [Settings](settings.md) has a Remote Hosts page (it was called Servers), before Engine, where a person sees the servers the app can use, chooses which one it shows sessions from, adds the server of another Mac and removes one ([ADR 0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md)).
A server is a `carrier server` running on another Mac; "This Mac" is the app's own sessions service and is always there.

## What the page does

- **Hosts**: one row per host, This Mac first and then each server added, in the order it was added.
  A row has the server's icon at the left (the Carrier mark unless the person chose another, `HostIcon`) with the state's dot at its corner (the accent for This Mac, purple for another Mac's), the name, and under it the state in a word, what the host is and its version:
  "Running · Local server · 0.26.0" for This Mac, "Connected · ws://100.101.102.103:47770 · 0.26.0" for a server that answered, "Unreachable · wss://host" for one that did not and "Looking… · ws://…" until it has (`serverRows`, `HostReach`).
  A server's address is shown as the app uses it, so the scheme can be read.
  The page looks at each server when it opens and every eight seconds after, all at once, by opening its sessions service, reading its hello and closing it (`RemoteHostsModel`); a server that does not answer is a state of its row, not an error.
  The host the sessions come from says "Showing sessions" in a green chip at the end of its row and each other host has a Show sessions button there (disabled while it does not answer): for now the sidebar shows the sessions of one host at a time, and the button is how that is changed.
  A click anywhere on a row makes it the one in use: the sessions, their chat, the projects and the folders of the project sheet come from that server from then on, the list of sessions is asked again and the sessions service is looked at again (`SessionsClient.refreshSessions`, `SessionsHostStarter.checkAtOpen`).
  The secondary click on an added server's row opens a menu with its icon (`setIcon`), the way to change it later.
  Each added server has a trash icon (no question first: adding it again takes its name, address and token); removing the one in use goes back to This Mac.
  The footer says that sessions come from one host at a time for now, that the project sheet lists every host, and that the engine, files and terminals still use this Mac.
- **Add Remote Host…**: a small Secondary button at the right of the group's title opens a compact sheet, 580 pt wide and as tall as its content (its fields 300 pt wide, so a long address fits) (`AddRemoteHostSheet`).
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
  A server that was added is not made the one in use: the person chooses it in the list, or in the host chip of the project sheet, whose menu has the same Add Remote Host… ([projects](projects.md), `HostChip`, `HostMenu`).
- **Use a server on another Mac**: three rows that say how: run `carrier server` there, listening on its Tailscale address (`--listen`); copy its address and, unless this Mac is signed in to the same Tailscale account, the token, which is the file `server.token` in its Carrier folder; add it here.
- The Settings search finds the page and its two groups (`SettingsIndex`: `servers.hosts`, `servers.use-another-mac`).

The registry is `ServerRegistry.shared`, which the app points at `servers.json` and the Keychain at launch; under `--fixture` and `--selftest` it stays in memory, so the page works there and keeps nothing.

## Where it lives in the code

- `CarrierCore/Settings/ServersPage.swift`: `serverRows(choices:active:thisMac:reach:)` (the rows' words, their dot and which one is in use) and `serverAddProblem(_:)` (a `ServerProblem`, or any other error as the Keychain's, into words), tested in `ServersPageTests` in both languages.
- `CarrierCore/Server/ServerRegistry.swift` and `ServerAddress.swift`: what is kept and the rules for what is typed; `Carrier/Platform/KeychainTokenStore.swift`: the Keychain.
- `Carrier/Features/Settings/ServersTab.swift`: the page, thin; `AddRemoteHostSheet.swift`: the sheet; `RemoteHostsModel.swift`: whether each server answers; `ServerTile.swift`: the mark and dot of a row; `SettingsPage.servers` (`CarrierCore/Settings/SettingsPage.swift`, the sidebar tile in `SettingsSidebar.swift`, the dispatch in `SettingsPages.swift`).
- Its words are the `servers*` copy keys and `settingsPageServers*`.

The page still chooses one server at a time: seeing the sessions of every host together, each tagged with its host, is the next step, with a client per host, a host picker in New session and the project sheet grouped by host ([the hand-off](../specs/server-front-door.md)).

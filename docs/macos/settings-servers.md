# Settings: the Servers page

The System group of [Settings](settings.md) has a Servers page, before Engine, where a person chooses which server the app uses, adds the server of another Mac and removes one ([ADR 0069](../adr/server/0069-the-app-reaches-a-server-through-an-async-transport-and-a-connection-that-does-not-know-which-one.md)).
A server is a `carrier server` running on another Mac; "This Mac" is the app's own sessions service and is always there.

## What the page does

- **Server in use**: one row per choice, This Mac first and then each server added, in the order it was added.
  A server's row says its name and its address as the app uses it (`ws://100.101.102.103:47770`, `wss://host`), so the scheme can be read; the one in use has the check mark (`ChosenMark`).
  A click anywhere on a row makes it the one in use: the sessions and their chat come from that server from then on, the list of sessions is asked again and the sessions service is looked at again (`SessionsClient.refreshSessions`, `SessionsHostStarter.checkAtOpen`).
  Each server has a quiet Remove button (no question first: adding it again takes its name, address and token); removing the one in use goes back to This Mac.
  Under the group, a note says that with another server in use the engine, projects, files and terminals still use this Mac, since only the sessions and their chat move.
- **Add a server**: Name, Address and Token, and one button, Add.
  The address is what is typed (`mac-casa.tail1234.ts.net`, `100.101.102.103:47770`, `wss://host`): without a scheme it is `ws://`, and without a port it is 47770.
  A plain `ws://` address has to be on Tailscale (100.64.0.0/10, `fd7a:115c:a1e0::/48` or a `.ts.net` name) or loopback; anything else needs `wss://`, since the token would otherwise travel in the clear (`serverURL`).
  The token is a `SecureField`, goes to the Keychain through `ServerRegistry.add` and is never shown again, written to `servers.json` or logged.
  What is wrong is one orange line (`ProblemLine`) beside Add, in words: no name, an address that does not read, a plain `ws://` address that is not Tailscale or loopback, no token, or the Keychain refusing the token (the server is then not added).
  The line goes away when a field changes.
  A server that was added is not made the one in use: the person chooses it in the group above.
  The footer says how to get the two values: run `carrier server` on the other Mac; its token is the file `server.token` in the Carrier folder there.
- The Settings search finds the page, its two groups and the three fields (`SettingsIndex`: `servers.in-use`, `servers.add.name`, `.address`, `.token`).

The registry is `ServerRegistry.shared`, which the app points at `servers.json` and the Keychain at launch; under `--fixture` and `--selftest` it stays in memory, so the page works there and keeps nothing.

## Where it lives in the code

- `CarrierCore/Settings/ServersPage.swift`: `serverRows(choices:active:)` (the rows' words and which one is in use) and `serverAddProblem(_:)` (a `ServerProblem`, or any other error as the Keychain's, into words), tested in `ServersPageTests` in both languages.
- `CarrierCore/Server/ServerRegistry.swift` and `ServerAddress.swift`: what is kept and the rules for what is typed; `Carrier/Platform/KeychainTokenStore.swift`: the Keychain.
- `Carrier/Features/Settings/ServersTab.swift`: the page, thin; `SettingsPage.servers` (`CarrierCore/Settings/SettingsPage.swift`, the sidebar tile in `SettingsSidebar.swift`, the dispatch in `SettingsPages.swift`).
- Its words are the `servers*` copy keys and `settingsPageServers*`.

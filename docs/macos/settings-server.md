# Settings: the Server page

The first row of the [Settings](settings.md) sidebar, alone and with no heading, is the Server: the server of this Mac, the one thing nothing else in the app works without ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
Its tile is the Carrier mark (`BrandLogo.mark`) on the accent, a little bigger than the other rows' tiles, with its name and under it a dot and one line: "Running · 0.26.0", or Stopped, Starting…, Stopping… or Looking… (`ServerBlock`, `serverBlockLine`).
The dot is the state's colour and the line is its word.

For now the server is the sessions service; the engine and the terminals join it when they run under the same server.

## What the page shows

- **Status**: one row, "Carrier Server", with the mark at the left and the state's dot at its corner, the state in words under the name, and at the right the one thing a person can do:
  Stop Server… while it runs, which asks first ("Stop the server?": the sessions that are working on this Mac end, their history is kept, the sessions on other Macs are not touched), Start Server while it is stopped, and a spinner while it starts, stops or is being looked at.
  A Stop that did not work says so in orange under the name.
  Under it, Sessions says how many are working and how many there are, and Connection says how the app reaches it (Local, no token).
- **Version**: what the server reports (`hello`'s `version`) and Compatibility, which compares it with the app's number: Compatible when they are the same, "Older than the app. Restart it." when the server is older, "Newer than the app" when it is newer, a dash when either cannot be read (`serverCompatibility`).
  The server is part of the app and updates with it, as the footer says.

The page is about this Mac whichever server the app shows sessions from: with a server of another Mac in use it still says whether the one on this Mac runs, and Start starts the one on this Mac.

## How it reads and acts

- `ServerStatusModel` (`Carrier/Features/Settings/ServerStatusModel.swift`) asks the sessions service's socket (`HostProbe`) and, when it answers, lists its sessions.
  The page asks again every three seconds while it is open; the sidebar's row asks when the window opens and when the app comes back to the front; both ask after Start and Stop.
- Start is `SessionsHostStarter.startThisMac`, the start the app already does (with its alert when it cannot).
  Stop sends the service `stop` and waits up to 15 s for its socket to go, as the replacement of an older service does.
- The words and the rules are pure functions in `CarrierCore/Settings/ServerPage.swift` (`serverStatus`, `serverBlockLine`, `serverStatusDetail`, `serverCompatibility`, ...), tested in `ServerPageTests` in both languages; the view is `ServerTab.swift`.
- The Settings search finds the page and its rows (`SettingsIndex`: `server.status.server`, `.sessions`, `.connection`, `server.version.installed`, `.compatibility`).

## Not yet

The uptime, "Allow other Macs to connect" (the address and token of this Mac's own server for another Mac to add) and a server that is more than the sessions service wait for the parent process that supervises its children ([ADR 0068](../adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md)).
The Remote Hosts page still chooses one server at a time.

# 0116 - The desktop app shows the web page over a `carrier web` of its own

- Status: accepted
- Date: 2026-12-26
- Extends: [0115](0115-the-web-client-is-served-on-this-machine-behind-a-token-and-its-server-does-what-a-page-cannot.md)

## Context

The web client brings Carrier to Linux and to older versions of macOS, but a tab cannot hold the machine awake, take every key, or stay in the tray.
Electron can, around the same page.
Its main process could serve the page itself, use the `carrier web` that is running, or run one.

## Decision

**The app starts `carrier web --attached` and shows its page**, the same one a browser gets.
Nothing of Carrier runs inside Electron, so its version of Node and its native modules are never Carrier's problem.

**That `carrier web` is the app's own**, even when another one runs.
It is always of the app's version, and closing a terminal or a tab never takes the app's page away.
The two share the files of `web/`, which are read before each change and written whole.

**They talk over the pipes of the process.**
The app says the token first, and Carrier answers with its port and a one-use code.
Carrier ends when its input ends, so none is left behind however the app ends.
One that dies is replaced by another with the same token and port, and the page reconnects by itself.

**The port is chosen once, from 47781 to 47799, and kept** in `desktop/port`.
The browser keeps preferences by address, port included.

**The page has no more rights than in a browser**: sandbox, no Node, no other address, and only the permissions on a list.

## Considered

- An address of its own (`carrier://app`) would not depend on a port.
  It needs the server to accept a second origin and the page to learn where the WebSockets are, for a conflict that is rare and that the app can explain.
- Sharing the `carrier web` that runs: its version can be another, and ending it in its terminal would take the app down.

## Consequences

- A program that takes the kept port stops the app from opening until it leaves it; the app says which port it is.
- The app and a browser keep their preferences apart, as each client does.

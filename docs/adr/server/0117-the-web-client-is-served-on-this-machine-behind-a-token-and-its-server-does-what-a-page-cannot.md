# 0117 - The web client is served on this machine behind a token, and its server does what a page cannot

- Status: accepted
- Date: 2026-12-25
- Extends: [0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md), [0075](0075-the-app-keeps-a-connection-to-every-host-at-once.md)

## Context

Carrier has native apps for the Mac and the iPhone.
A client in the browser brings it to Linux and to older versions of macOS, and Electron can wrap the same page later.
A page cannot open a Unix socket, start a program, read a file or keep a secret from the scripts it runs, and any page open in the browser can reach 127.0.0.1.

## Decision

**`carrier web` is a process of its own on 127.0.0.1**, not a part of `carrier server`, which goes on refusing browsers.
Every run makes a token; a link with a one-use code gives it to the page, and everything but the page's files needs it, together with this page's own origin.
There is no login screen: whoever can run `carrier web` is the person.

**What belongs to the machine is asked of `carrier web`, never of a service.**
Starting Fleet, sharing this machine, looking at its programs and keeping the list of other hosts are the requests of `src/machine`, over `POST /machine`.
Another machine can reach a service through `carrier server`, and none of this is for another machine to do.

**Other hosts are reached through `carrier web`.**
The page asks for a host by its id, and `carrier web` opens the connection with the address and the token of `web/hosts.json`, which only the user can read.
The page never gets the token of another host.
The list is this client's own, apart from the Mac app's.

**The client is written in layers**: `features` draws, `core` holds the state and the rules with no React and no browser, `connection` carries.
What a platform can and cannot do is asked by name (`globalDictation`, `keepAwake`), never by which platform it is, so Electron is another carrier under the same core.

## Consequences

- A script that ran in the page could drive this machine, so the page has a strict content policy and never draws an agent's text as HTML.
- The lists and the end of each conversation are kept in the browser's own database, to open fast and to read with no connection; Settings › General says how much they take, limits them and clears them, and the ones of a host go with it.
- Opening the page to a network is another decision, with accounts and its own access.
- Starting `carrier server` at login stays the server's own (`carrier server install`); a page only says whether it is installed.

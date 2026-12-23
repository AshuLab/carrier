# 0111 - A remote connection proves it is alive, and a check with no answer is not a no

- Status: accepted
- Date: 2026-12-23
- Amends: [0072](0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)

## Context

The remote connection of [0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) runs over Tailscale, where a path changes, slows down and comes back while both ends stay the same.
It was not stable, for two reasons.

The server refused the owner's own devices.
[0072](0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md) asks the `tailscale` command who a device is, and that command sometimes hangs: it answers in about 40 ms, and 1 call of 80 on a busy Mac reached the 5 second limit.
The binary inside the Tailscale app, run outside a terminal, tries to open its window instead, says so on its standard output and exits 0.
Every failure was read as "not the owner's device", answered with a 401 and kept for 5 seconds; one server's log had 165 of them for a phone of its owner.

The app did not know when its connection was dead.
A socket that dies while a machine sleeps or changes network gives no close, so it was found only when a read timed out, up to a minute later.
The opposite was wrong too: one slow request ended a connection that worked.

## Decision

**A check with no answer is not a no.**
The server tries the `tailscale` command a second time, tells it to be a command line (`TAILSCALE_BE_CLI=1`), and keeps apart "Tailscale says no" (a 401, kept 5 seconds) from "Tailscale did not answer" (a 503, never kept, and logged).
It fails closed: with no answer only the token lets a device in, and an older answer is never used past its 30 seconds.

**The connection proves it is alive.**
The app pings a remote connection that has been quiet for 10 seconds and ends it when nothing arrives in 15 more; anything received counts as life.
The server counts any message as life too.

**A signal asks for proof, and only a missing proof replaces the connection.**
A change of network or the Mac waking makes the app ping at once and forget its back-off.
A request that timed out does the same, and a second one in a row drops the connection, so one the service is stuck on still heals.
The phone coming back from the background replaces its connections without asking, since the system ends their sockets.

**One failure is not news.**
The first failure after a host was answering is tried again at once, and the person is told if that fails too.
A refusal is told at once.

## Alternatives considered

A shorter safety read: finds a dead socket sooner, but it costs a list each time, and a slow answer still reads as a dead connection.
Replacing the connection at every signal: simpler, but Tailscale keeps the address through a change of network, so most connections survive it.
Using the last "own device" answer while Tailscale does not answer: hides the failure, but lets in a device that was just removed.
Asking Tailscale through its local socket and not its command: no process to hang, but its place and its permission depend on how Tailscale was installed.
Several addresses for one host, racing them: useful when a host is also on the local network, but the server listens on one address and Tailscale already finds the direct path.

## Consequences

An app that talks to an older server still gets a 401 for a check with no answer, and tries again as before.
A quiet remote connection costs a ping every 10 seconds while the app runs.
An unreachable host can take 15 seconds, not 5, to be told as such, because the first message now has time for a slow path.
A single reply that takes longer than about 10 seconds to arrive can still end the connection, because the pong waits behind it and a second request times out meanwhile.
A host that goes away is told within about 40 seconds: 25 to find the dead socket and 15 for the new attempt.
Each action still opens a connection of its own, so an action on a slow path pays for the handshake; sharing one is a later step.

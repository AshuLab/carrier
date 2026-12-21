# 0109 - A device is blocked by a list on the server's machine, and the token can be renewed

- Status: accepted
- Date: 2026-12-21
- Amends: [0072](0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md)

## Context

[0072](0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md) lets the owner's own devices in with no token and says there is no per-device list or revocation inside Carrier.
[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) says a second person or device needs a token per client that can be revoked.
There are now several devices per server, a phone among them, and the person cannot see which ones are connected nor keep one out.
Ending a connection is not enough: the app of that device connects again within seconds.

Whoever is connected can run agents, which is full control of the machine: they can read the token, and run the commands that change the list.
So nothing inside Carrier contains a device that has already been in, whether it is a list or a token per client.

## Decision

The server notes the devices that connect and when each was last seen, and the person can block one of them.
A blocked device is refused with a 403 on `/info` and on an upgrade, even with the token and even when it is an own device, and its open connections end.
That 403 carries `X-Carrier-Refusal: blocked`, so a client does not take another one (a browser's, a proxy's in the middle) for it.
A device is known by its stable id in Tailscale, and by its address only when Tailscale does not answer.
Its name is the one it has in Tailscale, since the host name an iPhone gives is "localhost".
Clients that come through the server's own machine (an SSH tunnel) cannot be told apart: they are one entry with no name, and cannot be blocked.
The token can be renewed: whoever came in with the old one is out at once, and own devices stay.
Devices leave the list after seven days without connecting; blocked ones stay until they are allowed.

Only commands on the server's machine (`carrier server block`, `allow` and `new-token`) make these changes, by writing files the running server reads again each second.
No request of the remote connection reads the list or changes it.
A list of blocked devices that cannot be read never counts as empty: the server does not start with one, and one that is running keeps the last it read.

Blocking is for keeping order among devices, and it is not a defence against a stolen one.
A device that joins the tailnet again is another device to Tailscale, and to this list.
The app and the command say that a lost device has to be removed from Tailscale too.

## Alternatives considered

A token per device: each could be revoked by itself, SSH tunnels included, but it changes the pairing on the server, the Mac, the iPhone and the QR, brings back a secret between the person's own machines, which 0072 removed, and does not contain a device that was already in either.
It stays the way to give access to someone else.
Only a Disconnect button: the device is back within seconds.
Requests on the remote connection to block and allow: the app would not need the command, but any device with the token could keep the owner out.
A signal to the running server instead of reading the files again: quicker, but a signal that arrives before the handler is set ends the process, and it says nothing when it is lost.

## Consequences

The person sees who uses the server and can keep a device out without touching the others.
The clients have a new refusal to put in words: that 403 is "This server blocked this device", in the Mac and the iPhone; an app older than this says the server refused it as a browser.
Every connection from the tailnet now asks `tailscale whois`, with the token or without it; the answer is kept as 0072 says.
A server older than this ignores the files, so the change holds after it is restarted, and the command says so.

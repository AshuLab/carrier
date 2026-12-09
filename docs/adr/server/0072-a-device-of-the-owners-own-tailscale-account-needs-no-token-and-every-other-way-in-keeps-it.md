# 0072 - A device of the owner's own Tailscale account needs no token, and every other way in keeps it

- Status: accepted
- Date: 2026-12-05

## Context

[0068](0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md) opens the server to another machine with a WebSocket that checks a token.
The token is full control of the machine (its sessions, its folders, its agents), it is a file the person copies by hand from one Mac to another, and it is the only check the server makes: Tailscale's 100.x addresses are not routable on the internet, but nothing in Carrier asked who was behind one.
The person who asked for this wanted the remote connection to be as easy as the local one, and wondered whether Tailscale, which already knows who each device belongs to, could say it instead.
Rex, the product this work compares itself with, trusts a caller "based only on how they connect": by default only the Tailscale user who owns the machine gets in, and anyone else needs an explicit flag.

`tailscale whois --json <ip>` answers, for an address of the tailnet, the node (its owner's user id and its tags) and the user (id, login), and `tailscale status --json` says which user this machine is signed in as.
Both work with the Tailscale a Mac already has, with no sidecar and no change to the person's tailnet.

## Decision

The remote connection lets in a connection with no token when it arrives on an address in 100.64.0.0/10 and `tailscale whois` says the device has no tags and belongs to the user this machine's Tailscale is signed in as.
Everything else is checked as before: a loopback client (and so an SSH tunnel, which arrives from the Mac's own address) needs the token, and so does a device shared in from another account, a tagged device (a server a person does not own) and any address outside the tailnet.
A browser (a request with an `Origin`) is refused whatever the identity says.
What Tailscale answered is kept for 30 seconds (5 for a refusal), so a connection costs no process and a device that was removed or changed hands is out within the half minute.
The token still works from anywhere, even from an own device, and a wrong token from an own device is let in by its identity.
The app lets a remote host be added with no token (the field says it is optional); a server that wants one answers 401 and the app says so.

## Alternatives considered

Keep the token only: simple and uniform, but it makes the person copy a secret between their own machines, which is the friction this decision removes, and it leaves the address as the only thing between the tailnet and full control.
Make the server its own device of the tailnet (an embedded node, as Rex does with `--tailscale`): the robust answer for a shared or headless machine, with its own tags and ACLs and no Tailscale needed on the machine, but it needs a Go sidecar or a library Carrier does not have; it stays for the standalone server.
Tailscale Serve with identity headers on a loopback listener: moves the check into Tailscale's proxy and needs HTTPS certificates and MagicDNS set up by the person.
Trust any device of the tailnet: far simpler than checking the owner, and wrong on a tailnet shared with other people or holding tagged machines.

## Consequences

Connecting two Macs of one person is "add the address", with no token to copy; the token is for SSH, for another person's device and for a machine without Tailscale.
The server depends on the `tailscale` command being reachable (the PATH or the app's own binary) and answering: when it does not, the check says no and the token still works.
A device the person signs in later to the same account is let in at once, and one they remove is out within 30 seconds; there is no per-device list or revocation inside Carrier.
Access for someone who is not the owner (a pairing code, Tailscale grants) is not decided here and is the next step.
Not yet checked from a second Mac: the check was run against this Mac's own address.

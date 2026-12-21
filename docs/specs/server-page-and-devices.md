# The Server page and its devices

Status: sharpening

## Problem

Settings › Server grew a group per way to connect: with sharing on it is seven groups and about thirteen rows, the QR is always on screen and the token is in three places, so the one switch a person came for is lost among them.
It also never says who is using the server: a person who shared this Mac with a phone, another Mac or someone else cannot see which devices are connected, and has no way to keep one out short of turning sharing off for all.

## Direction

The design is settled in [the prototype](../research/macos-app-design/explorations/server-connect-options.html), which was iterated with the person.

The page follows the order set up, connect, see who is there: Status; Startup; Connect from another device (the switch); With Tailscale (the row it has today, and Mobile device, a sub-screen with the QR, its link and Include the token); Without Tailscale (Over SSH, a sub-screen with its four steps and the tunnel's test); Network (Devices and View network map); Programs.
Nothing the page offers today is lost.
A sheet and tabs in the page were tried: the sheet hid what a person comes back to look at, and tabs left the QR always visible.
A row for "Another computer" was tried and cut, because the Tailscale row is that.
Connecting says "mobile device", not iPhone, since other systems will come.

Devices lists who is connected now, who was seen in the last seven days and who is blocked, with Block and Allow, and the access token with Show, Copy and Regenerate.
A phone drops its connection when its app goes to the background, so without the recent ones it would come and go all the time.

The network map draws this Mac in the middle, who uses it at the left and the servers it uses at the right.
A line with dots moving along it goes from who connects to who accepts, with one color for each direction, because access is one way: the one at the start sees and drives the sessions of the other, and not the reverse.
A machine that does both is drawn once, with two lines; it is recognised by its Tailscale name, so not through an SSH tunnel.
A server shows its color and icon of the sidebar and what goes on in it ("2 working · 1 needs you").
Motion runs only while the window is seen and Reduce Motion is off.
The map never says what other machines do among themselves, since this Mac cannot know.

Blocking is simple on purpose and is not a defence against a stolen device ([ADR 0109](../adr/server/0109-a-device-is-blocked-by-a-list-on-the-servers-machine-and-the-token-can-be-renewed.md)); the confirmation says to remove a lost one from Tailscale too.
A blocked device's app, on the Mac and on the iPhone, says "This server blocked this device" instead of asking for a token.

It ships as one PR with no epic, by the person's decision.

## Out of scope

- A token per device, and access for someone else by a pairing code.
- Giving a device another name than the one it has in Tailscale.
- Which session a device is looking at, traffic and latency.
- A history of connections beyond the last time each device was seen.
- An explicit "client only" mode: a Mac whose server is stopped and not shared already is one, and the map says so.

## Open questions

None.

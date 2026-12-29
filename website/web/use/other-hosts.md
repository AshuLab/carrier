# Use other hosts

The browser and Carrier Desktop can use the sessions of your other machines, as the Mac app does.

## Add one

Open **Settings › Remote Hosts** and press **Add Remote Host…**.
It needs the address, and the token when that machine is not on your Tailscale account: both are in **Settings › Server** there, once **Allow other devices to connect** is on.

This list is its own: a host you added in the Mac app is not in it, so add it here too.
The token stays with Carrier on this machine, and the page never sees it.

## Hand work to one

Type `@` in a message and choose the host: "run the tests on `@linux-box` while you keep going here".
The first time, Carrier asks whether the agents of the session's host may use it.
The permission is kept by the session's host, so one you gave in the Mac app counts here, and the other way round.

A host that does not answer is in the list, dimmed.
To see who may use a host, or to take it back, click it in **Settings › Remote Hosts**.

What the agent checks, where the session works and what comes back is the same as on the Mac: [Hand work to another host](/mac/remote-hosts/hand-work-to-another-host).

## Your voice stays here

Dictation and calls use the speech models of the machine that has the page open, not those of the other host.

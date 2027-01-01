# Work on another host

> Draft. This page answers: How do I start sessions, see projects and manage hosts in the sidebar?
>
> Draft. To add (0.32.0): "Notify me about this host" mutes one host.
>
> Draft. To add (unreleased): A project of another host can be changed from here: its name, icon, tags, defaults, actions and worktrees, and whether Fleet watches it. Its folder can be found again or deleted from that host's disk.

## "Here" is the device you write from

When you write to an agent on another host, Carrier tells it which device you are on.
Ask it to open something "here" and it knows that you mean your Mac or your iPhone, not the machine it runs on.
It cannot reach your device by itself: it shows you the content in the chat, gives you the command, or offers a session on that host when you have [let it use it](./hand-work-to-another-host).

The device's name is the one it has in Tailscale.
Through an SSH tunnel, the agent knows only that you are on another device.

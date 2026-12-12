# 0083 - The first run is a full-window onboarding that marks itself done on skip

- Status: proposed
- Date: 2026-12-10

## Context

A new person opens Carrier on a Mac that may have none of what it needs.
A session needs git and at least one agent (Claude Code, Codex or Antigravity), signed in; pull requests are better with the GitHub CLI; dictation, notifications and what an agent does on the Mac ask macOS for permissions.
Until now the app opened on its window and said what was missing only where it failed: the New session box, the Sessions home, a page of Settings.
[0017](../release/0017-carrier-is-installed-with-a-homebrew-tap-and-the-app-is-not-signed-with-a-developer-id.md) said that "a future Onboarding view will check it", and rejected a setup screen that installs tools for the person.

The agents' state is not the app's to read: it is the server's of This Mac ([0080](../server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md)), which the app starts in the background.
Some permissions are not Carrier's: Full Disk Access and Screen Recording matter to what an agent does, and macOS answers for the app that asks.
And there are installs that predate this decision, whose people must not meet a first-run screen after an update.

## Decision

**The first run is a flow of five steps that replaces the window's content, and skipping it marks it done.**
The steps are Welcome, Look, Agents and programs, System permissions and All set ([onboarding](../../macos/onboarding.md) has each one).

It replaces the window, not a sheet or a banner: the sidebar and the page are not in the tree while it shows, so it takes the keyboard and VoiceOver whole and nothing behind it can be acted on.
Skipping it and finishing it both set `onboarding.completed`; a person who skipped does not meet it again by itself.
Nothing on any step blocks Continue: the last step says what is still missing (git, an agent, or both) and Start using Carrier still works.

It opens by itself only for a person who has not seen it.
An install that was used before the flow existed is marked as seen, silently, by the setup the app saves on its first launch (the `shellSetup` default), read before this launch saves its own.
`onboarding.started` is set when the flow shows, so a clean install that quits mid-flow, which has already saved that setup, sees it again.
A scripted run (`--fixture`, `--selftest`, `--smoke-window`) never shows it and writes nothing, unless `--onboarding` forces it.

Reopening it is the same view: Welcome to Carrier… in the Carrier menu and a row of Settings › About open it over wherever the window was, and finishing leaves the selection where it was.
Only the flow that opened by itself lands on New session.

The agents and programs are looked at, never installed.
Each row says its state and, when something is missing or signed out, shows a fixed command with Copy and Open in Terminal, which runs it where the person sees it.
The agents are the server's answer, with a state of its own when the server does not answer, so "the server is down" is not read as "not installed".

The permissions of the agents (Full Disk Access, Screen & System Audio Recording) are Carrier.app's, and are read as such: Screen Recording by `CGPreflightScreenCaptureAccess` and Full Disk Access by a read-only open of what macOS keeps behind it.
An agent inherits them only when the app that is responsible for its process has them, which depends on who started it, and that has not been tried with a real build.
So the app says what Carrier itself has, shows them in their own group, and never counts them as attention in Settings: nothing in Carrier stops working without them.

## Alternatives considered

A sheet over the app.
It leaves the sidebar and its shortcuts alive behind it, so the flow would have to defend itself against ⌘N, a click on a session and the menu, and a person could start a session before git is there.

A banner in the Sessions home.
It is easy to miss and to dismiss without reading, and it has no room for the look, the permissions and how the pieces fit together, which are what a person asks on the first day.

A wizard whose Continue waits for each step to be ready.
A person who uses a remote host has no agent on this Mac, and one who will install git next hour is not helped by a screen that refuses to let them see the app.
Every step is optional and the last one says what is missing.

Installing the tools for the person.
It is the setup screen 0017 already rejected: Carrier cannot install Node, a login needs the person's account and sometimes a password, and what it ran would not be what they see.
The row shows the command and runs it in Terminal when asked.

A permission flow for each agent.
What an agent has depends on which app is responsible for it, and Carrier cannot see that from here.
A flow per agent would claim an answer the app does not have; the row says what Carrier has and opens the pane where the person decides.

Showing it again to everyone after an update.
It would put a screen in front of installs that already work, so an install that was used before is marked as seen instead.

## Consequences

A new install opens on the flow and then on New session.
A person who skips has made a choice and is not asked again, but can always find it again in the menu and in About.

The flow begins looking at the agents when it opens, so it starts the server of This Mac in the background (with "Start this Mac's server when the app opens" on, as the app does at open), and the Agents step is usually answered when the person gets to it.

Telling an existing install apart relies on the setup saved at first launch, which every release since 0.1.0 writes.

The two agent permissions have answers that are the app's own.
The Full Disk Access probe reads two paths and can say unknown; Screen Recording can be out of date until the app is opened again.
Both say so, and neither is a promise about an agent.

The app is still signed ad hoc, so macOS drops the Accessibility grant when Carrier updates, and Settings › Permissions has Reset for it.
Signing with a Developer ID is being obtained: it will supersede the unsigned-app assumptions of 0017 and make that grant survive updates.
It is not done, and nothing in this flow depends on it.

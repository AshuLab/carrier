# 0085 - Carrier no longer checks the health of the machine after the first run

- Status: accepted; amends [0080](../server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) (the health a draft asked of its host) and builds on [0083](0083-the-first-run-is-a-full-window-onboarding-that-marks-itself-done-on-skip.md)
- Date: 2026-12-10

## Context

The health check ([the spec](../../specs/health-check-in-the-app.md), v0.1.0) answered "does this host have what a session needs?" in two places.
A Health page in Settings drew the checks of the engine and of the sessions service.
The New session draft read the `health` request of the sessions service, which said for `git`, `gh` and the CLI of each agent whether it was ready, missing, signed out or unknown, and switched off what a failure breaks, with its reason and a fix button (`claude auth login`, `codex login`, `gh auth login`, worktrees off without git).
The MCP tools `agents` and `capabilities` carried the same verdict to an agent as a `state`, and two error explanations of the sessions service used it to say why a session could not start.

The Health page was removed earlier, in 0.30.0 ([0080](../server/0080-settings-configure-the-server-of-this-mac-and-the-app-has-no-server-in-use.md) says so in its sidebar section).
The first-run onboarding ([0083](0083-the-first-run-is-a-full-window-onboarding-that-marks-itself-done-on-skip.md)) now looks at git, `gh` and every agent, with the state of each and a command to copy or run in Terminal, and it never installs anything.
That left two places that answer the same question, with two sources of truth for "what is installed": the onboarding, and a store in the app that kept the answer of `health` per host.

## Decision

**The first-run onboarding is the one place where Carrier checks git, `gh` and the agents, and nothing checks them after it.**

What goes:

- The `health` request of the sessions service, with its probes and the thirty-second cache that kept its answer.
- The app's store of the verdicts and every reader of it.
- The fix buttons of New session, and the notes "signed out" and "missing" on an agent, and the draft that switched off worktrees when git was missing.
- The `state` of the agents the MCP tools list (`agents`, and `capabilities` with it), and the two error explanations of the sessions service that read the verdict.

What stays: `carrier doctor` in a terminal, the onboarding, and the agents' own errors.

A person who starts a session with an agent that is not installed or not signed in gets that agent's own error, as the sessions service reports it, and no button.
The onboarding can be reopened to look again: Welcome to Carrier… in the Carrier menu, and the row "Get Started with Carrier" of Settings › About.

Hosts of an older version still answer `health`.
The app never asks, and a host that stops answering it loses nothing the app uses.
The request leaves the protocol with this change, so a new host does not answer it.

## Alternatives considered

Keep the verdict in New session next to the onboarding.
It is the duplicate this record removes: a request on every host, a probe cache, and a second answer to "what is installed" that could differ from the onboarding's.

Keep the request and use it only from the onboarding.
One screen that reads it once is not worth a cache and a contract on every host.

Bring the Health page back.
The first run is when a person needs the answer, and the onboarding gives it; a page of Settings would be a third place.

## Consequences

New session no longer says that an agent is signed out or missing, and offers no fix.
The session fails after the first message with the agent's own error, which is what happened before the health check existed.

Nothing in the app tells a person that a login expired.
They find out when a session fails, or by opening the onboarding again from the menu or Settings › About.

An agent that reads `agents` no longer knows whether another agent is signed in, and learns it when `delegate_start` fails.

The protocol loses a request.
A newer app against an older host works, because the app does not ask; the older host keeps a probe nobody uses.

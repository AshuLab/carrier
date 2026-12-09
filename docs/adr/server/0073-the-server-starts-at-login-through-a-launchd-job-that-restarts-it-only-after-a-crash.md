# 0073 - The server starts at login through a launchd job that restarts it only after a crash

- Status: accepted
- Date: 2026-12-05

## Context

For another device to connect, the server has to be there when nobody has opened the app.
Until now `carrier server` was a process the person (or the app) started, which did not survive a reboot or a crash, and `carrier server start` ran it detached from nothing in particular.
The server also listens on Tailscale's address, which at login may not exist yet: Tailscale can start after the job, and a server that exits for want of an address would be started again by the supervisor in a loop with nothing to bind to.
Rex does this with the services of each system (systemd units, FreeBSD rc, a Windows service); on the Mac it only says its app runs the server.

## Decision

`carrier server install [--listen …]` writes a launchd job of the user, `~/Library/LaunchAgents/dev.ashulab.carrier.server.plist`, loads it and so starts the server; it needs no administrator and no app.
The job runs at login (`RunAtLoad`) and is restarted only after a crash (`KeepAlive` with `SuccessfulExit` false): a clean exit, which `carrier server stop` makes with SIGTERM, stays stopped until the next login or `carrier server start`, which loads the job again.
`uninstall` unloads the job, deletes it and ends the server.
`--listen tailscale` (or `tailscale:<port>`) means this Mac's Tailscale address, found when the server starts: it waits, looking every five seconds, until Tailscale runs, and fails at once only when Tailscale is not installed.
The job decides where the server listens: `install` run again without `--listen` keeps it, and `start --listen` while the job is installed is an error that says to use `install --listen`.
`status` says in words whether the process that runs is the one launchd keeps (`Supervised`), and `logs` shows the server's log.
The app's Startup switch runs `install` and `uninstall`, and turning it off starts the server again by hand when it was running, so the switch does not end it.

## Alternatives considered

A login item of the app: dies with the app and needs it installed on the machine; the standalone server has no app.
Always restart (`KeepAlive` true): makes `stop` impossible, since launchd would start it again at once.
A system daemon (`/Library/LaunchDaemons`): starts at boot before anyone logs in, but needs an administrator, runs as root unless configured, and the server works on one person's folders and credentials.
Fail when Tailscale is not up and let launchd retry: a loop that fills the log and makes the first minute after login noisy; waiting in the process is quiet and exact.
Separate verbs `enable` and `disable` for the job: considered, and dropped after reading Rex, whose `install` and `uninstall` register the service the same way; the names match launchd's own words.

## Consequences

A Mac with the job installed has its server up after every login, with or without the app, and after a crash.
`stop` is honest: the server stays stopped until the next login or a `start`.
The job runs the `carrier` it was installed from, with a PATH of its own (node's folder, Homebrew's, `/usr/local/bin`, the system's) and the `CARRIER_HOME` it was installed with, so it must be installed again after `carrier` moves or after Homebrew changes its path on an upgrade.
Only the Mac has this; Linux (systemd) and Windows would need their own job, which is not built.
Checked with a throwaway job: a killed process was started again with a new pid, and a clean stop stayed stopped.
Not checked: a real reboot, and the app's switch against the real job.

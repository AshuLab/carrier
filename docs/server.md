# The server

The server is what keeps a machine's sessions, projects and folders and lets the macOS app, the `carrier` command and, from another machine, the app of a second Mac reach them.
Every Mac that runs Carrier has one: this page is how it runs, how another device connects to it, how to leave it running with nobody at the keyboard and what to check when it does not answer.
The words are in [the glossary](glossary/server.md), the decisions in [0068](adr/server/0068-the-server-is-layered-into-protocol-connection-and-services-and-a-front-end-reaches-it-locally-or-remotely.md), [0072](adr/server/0072-a-device-of-the-owners-own-tailscale-account-needs-no-token-and-every-other-way-in-keeps-it.md) and [0073](adr/server/0073-the-server-starts-at-login-through-a-launchd-job-that-restarts-it-only-after-a-crash.md), and the commands in [the command line](cli.md#server-remote-connection).

## What runs

- **The services**: the sessions service (the chat sessions, projects and folders), the engine and, while a phone calls, the call service ([calls from the iPhone](ios/calls.md)). Each is its own process with a Unix socket in the Carrier folder; the app and the command line on the same Mac use those sockets, with no token.
- **`carrier server`**: the door for another machine. One WebSocket port that joins a client to a service's socket. It starts the sessions service and the call service when a client asks and they are not running (each leaves a minute after its last client); it never starts the engine, which needs a config.
- **Where things are**, in the Carrier folder (`~/.carrier`, or `CARRIER_HOME`): `server.token` (the token, made on first use, user-only), `server.id` (the server's id, the same across restarts), `server/server.json` (that it runs: pid, address, start time; removed when it stops) and `server/logs/` (`server.log`, `start.log` with what `start` printed and `agent.log` with the login job's output).

## Three ways to run it

| You want | Run | It survives a crash or a reboot |
|---|---|---|
| To try it now | `carrier server start` | No |
| It always up on this Mac | `carrier server install --listen tailscale` | Yes, from the next login |
| It inside your own supervisor | `carrier server --listen …` in the foreground | What your supervisor does |

- `start` runs it detached from your shell and returns when it listens. `stop` ends it.
- `install` is macOS only (it writes a launchd job, `~/Library/LaunchAgents/dev.ashulab.carrier.server.plist`, with no administrator needed) and starts the server as it loads it. It starts at every login and again after a crash, and `stop` ends it for good until the next login or a `start`, which loads it, and first writes it again for the `carrier` that runs it when what the job runs is gone (so a job an older app installed follows the app's new engine). `install --at-login` writes the job without starting it. `uninstall` removes the job and ends the server. Run `install` again with `--listen` to change where it listens; without it, it keeps where it was.
- The job runs the `carrier` it was installed from, with the `CARRIER_HOME` it was installed with: install it again if `carrier` moves (a Homebrew upgrade can change its path).
- In the app, Settings › Server has the same two things as switches: *Allow other devices to connect* (`start` and `stop`) and *Keep the server running* (`install` and `uninstall`).

## Where it listens

`--listen host:port` takes a loopback address or one of Tailscale's (100.64.0.0/10) and nothing else, so it never opens to the local network or the internet by itself. The default is `127.0.0.1:47770`.
`--listen tailscale` (or `tailscale:<port>`) is this Mac's Tailscale address, found when the server starts: it waits, looking every five seconds, until Tailscale runs (at login it may not be up yet) and fails at once only if Tailscale is not installed.

## How another device connects

| Way | Address to add | What lets it in |
|---|---|---|
| Tailscale, your own account | `<this Mac's name>.ts.net:47770` | Nothing to copy: Tailscale says whose device it is |
| Tailscale, another account or a tagged device | the same | The token |
| SSH, no Tailscale | `127.0.0.1:47771`, after `ssh -N -L 47771:<where it listens>:47770 you@this-mac` | The token (see below) |

- In the app: Settings › Remote Hosts › Add Remote Host…, with the address; the token is optional. Settings › Server shows the address, the token (behind an eye) and the SSH line, and invites a person with no Tailscale to get it and an account.
- From a script: a WebSocket to `ws://<address>/sessions` or `/engine`, with `Authorization: Bearer <token>` unless the device is an own device; the protocol is [the sessions service's](specs/sessions-service.md). `GET /info` says which server it is and which services have a socket.
- **SSH needs Remote Login on this Mac** (System Settings › General › Sharing; `sudo systemsetup -setremotelogin on` needs Full Disk Access for the terminal). The other device reaches the Mac by its Bonjour name (`Mac-Studio.local`) or its address on the local network. The tunnel takes port 47771 on that device so it does not clash with a Carrier server of its own; the first connection asks to trust the Mac and for its password, and then prints nothing. To check the tunnel before adding the host: `curl -i --oauth2-bearer <token> http://127.0.0.1:47771/info` answers 200 with the server's id, and without the token 401.
- A browser is always refused (403), and a path that is not a service is a 404.

### Who is let in without a token

A connection that arrives on a Tailscale address is an **own device** when `tailscale whois` says the device has no tags and belongs to the same user as this Mac's Tailscale. That is checked when it connects, and what Tailscale said is kept 30 seconds, so a device you remove is out within the half minute.
When Tailscale does not answer, the server asks a second time, and if that fails too the connection needs the token or gets a 503, and the next one asks again.
Loopback never counts, and neither does this Mac's own Tailscale address, so an SSH tunnel needs the token wherever the server listens. So does a device shared with you from another account, and a tagged server.
The token is full control of the machine and so is an own device: keep `server.token` private and turn sharing off when it is not needed. A wrong token from an own device is let in anyway; one from any other is a 401 with no body, or a 503 when Tailscale did not answer.

### Keeping a device out

`carrier server status` lists the devices that use the server and the ones seen in the last seven days.
`carrier server block <device>` keeps one out, even with the token, and `carrier server allow <device>` lets it back.
`carrier server new-token` ends whoever came in with the token, SSH tunnels included; your own Tailscale devices stay.
If you lost a device, remove it from Tailscale too: whoever was connected had full control of this Mac, and a device that joins your tailnet again is a new one for this list.

## Looking at it

- `carrier server status` says whether it runs, for how long, where, whether the login job keeps the process (`Supervised: yes`) or it was started by hand, the job, the token file, Tailscale and the log. It exits 1 when the server is not running; `--json` always exits 0 and is what the app reads.
- `carrier server status` also prints the **server code**: a QR in the terminal and, under it, the link it holds, `carrier://server?url=ws://<address>&id=<server id>`.
  A phone running Carrier scans it to add this server.
  The address is the one a phone reaches: the Tailscale name and port when the server listens on Tailscale, else the address it listens on.
  A server that listens only on this machine has no code, and the line says a phone cannot reach it.
  The link has no token, so a device that is not on your Tailscale account is asked for it; `carrier server status --with-token` puts it in the code.
  Whoever sees a code with the token can use the server, so show it only to the device you mean.
  `--json` carries the link as `code: { address, link }`, never with the token.
  The values of the link are percent-encoded (`:` and `/` stay as they are), and the token is read from `server.token` only when `--with-token` is given and never written to a log.
- `carrier server logs` prints the last 50 lines of `server.log` as time, level and message; `-n 200` for more and `-f` to follow it.
- Settings › Server shows the state, how long it has been up (and an ⓘ with the process, version, address, id and log), the Startup switch and, once sharing is on, Tailscale, the server code (the QR and its link, with an Include token switch that is off), SSH and the token.

## Other hosts a server may use

A server can keep the address, id and token of another host, so that its agents can use it ([ADR 0125](adr/server/0125-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)).
It keeps a host only after it reached it, and lists it without the token ([the requests](specs/sessions-service.md#allowed-hosts)).
The file is `sessions/state/allowed-hosts.json` of the Carrier folder, readable by your user only.
Whoever controls this server also reaches the hosts in it, and an agent with a shell can read it, as it can read `server.token`.

## A server with no screen

On a Mac or a Linux box that nobody uses at the keyboard (a build machine), you need one file: `carrier-server-<version>-<platform>-<arch>.tar.gz` from [the release](https://github.com/AshuLab/carrier/releases/latest), with `<platform>` `darwin` or `linux` and `<arch>` `arm64` or `x64`.
It holds `bin/carrier`, one executable with the engine inside and no need for Node, and no Claude, Codex or Antigravity: install the ones the server will use on that machine and sign in to them.
On a Mac the executable is signed ad hoc and not notarized: download the tarball with `curl` or `gh release download`, which leaves it unquarantined (one saved by a browser is quarantined, and macOS refuses it until `xattr -dr com.apple.quarantine carrier-server-<version>`).
Unpack it where it can stay, link `bin/carrier` onto your `PATH`, then:

```
tar -xzf carrier-server-<version>-darwin-arm64.tar.gz
ln -s "$PWD"/carrier-server-<version>/bin/carrier /usr/local/bin/carrier
carrier server install --listen tailscale   # starts now, at every login and after a crash (macOS)
carrier server status                       # the address and the token file
carrier server logs -f                      # what it is doing
```

On a Mac you can instead install Carrier with Homebrew (the command line is enough, [install](install.md)) and skip the tarball.
To update a server from the tarball, unpack the new one beside the old, point the link at it and run `carrier server install` again.
The executable is built with Bun's AOT compiler (`scripts/build-engine-aot.sh`, [ADR 0106](adr/release/0106-the-engine-can-be-built-as-one-executable-with-bun-aot-while-the-release-stays-on-node.md)) and packed by `scripts/pack-server.sh` ([ADR 0107](adr/release/0107-the-headless-server-ships-as-the-aot-executable-built-on-a-runner-of-each-platform.md)), and `scripts/check-engine-aot.sh` runs it on a `PATH` with no Node.
`carrier server install` from the executable puts the folder of the `node` on your `PATH` into the login job's `PATH`, so agents installed with npm (`#!/usr/bin/env node`) still start under it; install again after you change Node versions.
In `ps` every process of the executable shows as `carrier` (the server, the engine and the sessions service), since a Bun executable cannot change the name `ps` shows; under Node they are `carrier-server`, `carrier-engine` and `carrier-sessions-host`.

Then add its address from another Mac, with the token if that Mac is not on the same Tailscale account.
Mind that a Mac starts the job at *login*, not at boot: with no one logged in (after a reboot with no automatic login) nothing runs.
On Linux and Windows `install` and `uninstall` refuse (they are launchd's) and `start`, `stop`, `status` and `logs` are not tied to launchd (not tried there yet), so run `carrier server --listen …` from your own service manager; a unit or service of Carrier's own is not built.
A server that is its own device of the tailnet, with tags and ACLs, is not built either (it needs an embedded Tailscale node).

## When it does not work

| You see | Check |
|---|---|
| `could not listen on …: EADDRINUSE` | Another `carrier server` holds the port: `carrier server status`, or `lsof -i :47770`. Stop it, or use another `--listen`. |
| `--listen: … is not a loopback or Tailscale address` | Only loopback and 100.64.0.0/10 are allowed, on purpose. |
| `--listen: Tailscale is not installed …` | `--listen tailscale` needs it; use an explicit loopback address for SSH. |
| `waiting for Tailscale (it is Stopped) …` in the log | Open Tailscale and sign in; the server listens as soon as it runs. |
| `The login job listens on …, and --listen here would not change that` | The job decides where it listens: `carrier server install --listen …`. |
| The other Mac gets "did not accept this Mac" (401) | It is not an own device: paste the token, or check both Macs are signed in to the same Tailscale account and that neither is tagged. If it should be one, `tailscale whois <its address>` on this Mac shows what Tailscale says. |
| A device of yours gets a 503 and no token was sent | Tailscale on this Mac did not answer in time. The device tries again by itself. If it goes on, check that Tailscale is running and look for `Tailscale did not answer` in `carrier server logs`. |
| "The server is up but that service is not running" | An older server: update Carrier on that Mac. A current one starts the sessions service by itself. |
| `Supervised: no` after `install` | A copy started by hand holds the port: `carrier server stop`, then `carrier server start` (that puts it under the job). |
| It does not start after login | `carrier server status` (`Login job: installed, … not loaded`), then `carrier server logs` and `<folder>/server/logs/agent.log`. If `carrier` moved, `install` again. |

## What is not here yet

The app already keeps a connection to every host you added and shows their sessions together in the sidebar, notifies about them, and starts a session on any host that answers (the app has no "server in use": a new session starts on the host of what you selected, or the last host you used, and you can change it in the sheet that chooses where to work). Settings are the settings of the server on this Mac only, and Add project works only on this Mac. Not yet: Settings for each host (a remote host is configured on that host), the Usage page for a host (the page reads this Mac; the context button of a session reads its own host), files of this Mac attached to a message sent to another host (the app refuses them in words, because that host cannot read them), pairing or a code for a device that is not yours, a token per client that can be revoked, a terminal service, restoring the sessions that were working when the server stopped (stopping it ends them; their history is kept), starting at boot rather than at login, and a server that is its own tailnet device.
The next steps are in [the hand-off](specs/server-front-door.md).

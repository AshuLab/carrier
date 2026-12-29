# src/machine

What a front-end asks of the machine it runs on, and that is of no session and no epic ([ADR 0117](../../docs/adr/server/0117-the-web-client-is-served-on-this-machine-behind-a-token-and-its-server-does-what-a-page-cannot.md)).
`carrier web` answers it for its page over `POST /machine`; no service does, since another machine can reach a service.
The Mac app does the same by itself, in Swift.

- `requests.ts`: every request, each an object with `cmd`, checked with a strict schema.
- `answer.ts`: the reply of each one (`MachineReplies`) and the ports that do the work. A refusal has a code and its parameters, like a service's.
- `sharing.ts`: what is said of `carrier server` on this machine, and its names for SSH, and whether macOS has Remote Login on.
  `keepSharing` installs or removes its login job; only a Mac has one (`canKeep`).
- `programs.ts`: `git` and `gh`, and the `carrier` that answers, with its PATH.
- `show-file.ts`: shows a file in the file manager.
- `open-file.ts`: opens one in its program, only when it is of a kind that cannot run; any other is shown, since what an agent names can be a program.
- `github-picture.ts`: the public picture of a bot or a login, from `avatars.githubusercontent.com`, which the page itself cannot ask; nothing but the id or the login goes in the request.
- `hosts.ts`: the other machines, in `web/hosts.json` (mode 0600). `host-address.ts` has the rules of an address and `host-check.ts` asks a server who it is.
  `allowHost` lets the agents of one server use another host ([ADR 0126](../../docs/adr/server/0126-a-server-uses-another-host-only-after-the-person-allows-it-and-keeps-what-it-needs-to-reach-it.md)): it gives that server the token, which the page cannot.
- `dictations.ts`: what was dictated in the page (`web/dictations.jsonl`) and its counters (`web/dictation-statistics.json`), apart from the Mac app's.
- `dictation-audio.ts`: the recording of each one, a WAV in `web/dictation-audio`, only while the person keeps the audio. It comes and goes in pieces, so a long one fits in a request.
- `cleanup.ts`: the model servers of this machine that clean a dictation. It asks 127.0.0.1 and follows no redirect.
- `private-file.ts`: writes a file only the user reads.
- `refused.ts`: something the person can put right.

Rules:

- Nothing here starts a program of Carrier: it imports no command line. `src/terminal/cli/commands/web-machine.ts` gives it the ports, with the commands a person would type.
- The token of another host never reaches the page: a record says `hasToken`. It goes only to that host, and to the server the person lets use it. The token of this machine's server is answered only to `sharingToken`, when the person asks to see it.
- What is dictated is never in a log nor in an error.
- A token stays with the address it was given for.
- For a new request: its schema, its reply in `MachineReplies` (the handlers stop compiling without one), a port when it needs one, and a test in `machine.test.ts`.

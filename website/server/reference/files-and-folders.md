# Where Carrier keeps things

> Draft. This page answers: What is in the Carrier folder and what can I move or delete?
>
> Draft. To add (0.39.0): `server/devices.json` and `server/blocked.json`.
>
> Draft. To add (0.19.0): The folder of a session's worktree is removed by itself once its pull request is merged, or once archived and idle for 14 days. Files git ignores, such as a local `.env`, are lost; `worktreeCleanup` turns it off.
>
> Draft. To add (0.42.0): The voice models of calls are in `~/Library/Caches/dev.ashulab.carrier/call-models`, outside the Carrier folder.
>
> Draft. To add (0.43.0): `sessions/calls`, one folder per call; the models that hear are in `app/cache/models`, only the voices stay outside the Carrier folder.
>
> Draft. To add (unreleased): `sessions/state/allowed-hosts.json`, the other hosts this server may use, with their tokens; only your user can read it.
>
> Draft. To add (unreleased): `audio/` (the speech models of the audio core), `call/` (the calls of phones; `settings.json` is what was chosen for them), `web/` and `desktop/`.

## The id of a machine

`server.id`, in the Carrier folder (`~/.carrier`), tells one machine from another.
If you copy the folder to another machine, delete the file in the copy: Carrier makes a new one.
Do not delete it on a machine where Fleet has epics: Fleet would take them for another machine's and cancel them.

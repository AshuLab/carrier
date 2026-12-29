# web/src/core/fleet

- `fleet/`: Fleet. `fleet.ts` is its connection, which is polled since it does not say what changes, and its start; `kept.ts` keeps what it said last, to show its epics while it does not run; `standing.ts` is where it stands and whether it can start, and `start-on-open.ts` starts it when the app opens.
  What the Mac checks of the `carrier` program before a start has no place here: the page is served by it.
- `fleet/setup/`: the first setup, the rules of [the Mac app's](../../../../docs/macos/fleet.md): `facts.ts` is what the machine has, `draft.ts` the choices and what they start as, and `setup.ts` the steps and what the host answered.
- `fleet/epics/`: the epics, the rules of [the Mac app's](../../../../docs/macos/epics.md). `rows.ts` is where each one is, `groups.ts` how they are ordered and found, `actions.ts` what is done to them and `readings.ts` what is read of the one on screen.
  `words.ts` has what is said of one wherever it is shown, `quota.ts` the ways on for one out of quota, and `answers.ts` what the person writes to the ones that ask, with the draft of each stop.
  Of the one on screen, `history.ts` says which step each run belongs to and which runs are one session, `findings.ts` what a review found, `identity.ts` who a run acted as and `output.ts` what an agent did.

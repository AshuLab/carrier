# Follow Fleet from the phone

The Fleet tab has the epics of every host you added, in one list.
Its badge says how many of them need you.

The list is in the order you need it:

- **Your turn**: an agent has a question, two agents do not agree, an account has no quota or something failed.
- **Ready to test**: the work is reviewed, and waits for you to test it and merge it on GitHub.
- **Left halfway**: Fleet was stopped on their host.
- **Running**, **Queued** and **Finished**.

With two or more hosts, each epic says which one took it.
Nobody has taken an epic in the queue yet, so it names no host.
The filter keeps the epics of one host.
Pull the list down to look for new epics now.

## Open an epic

Tap an epic to see its steps, from the triage to ready to test, and what each agent did.
Tap an agent to read its session.
You can read it but not write in it: to say something to the agent, [answer the epic](answer-and-resume.md).

The button at the top right shows its side of GitHub: the pull request, its checks, its conflicts, the comments nobody resolved and its slices.

## When a host does not answer

Its epics stay in the list, dimmed, with how old that information is.
It may still be working on them.
You can answer and resume them again when the host is back.

## What you need

- Fleet set up on the host, which you do in Carrier on that machine ([set up Fleet](/fleet/start/set-up)).
- When several hosts share a repository, the latest Carrier on every one of them: an older one can take an epic that another host already has.

You give Fleet work by labelling an epic `solve:ready` on GitHub, not from the phone.

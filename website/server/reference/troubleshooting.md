# Troubleshooting

> Draft. This page answers: What do I check when something does not work: sessions, updates, the server and epics?
>
> Draft. To add (0.38.0): Under the executable every process shows as `carrier` in `ps`.
>
> Draft. To add (0.43.0): An old call is not in the history: it reached the age of "Delete calls after".

## Free an issue another machine holds

When several hosts watch a repository, the one that takes an issue keeps it until it is merged or cancelled, even if that machine never comes back.
To give the issue to another host:

1. Make sure that machine is not working on it, or two hosts will.
2. From a clone of the repository, delete its mark: `git push origin --delete refs/carrier/claims/<issue number>`.
3. Put the label `solve:ready` back on the issue. Fleet took it off when it started, and no host takes an issue without it.

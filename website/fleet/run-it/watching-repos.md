# Watching repos

> Draft. This page answers: How do I choose the repositories Fleet takes epics from?

## Several hosts

Several hosts can watch one repository: each issue is taken by one of them, which keeps it.
Update every host that shares a repository: one on an older version also takes what another has.
If you copy the Carrier folder (`~/.carrier`) to another machine, delete its `server.id` file in the copy, or both machines count as one host.

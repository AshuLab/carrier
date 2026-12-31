# Watching repos

> Draft. This page answers: How do I choose the repositories Fleet takes epics from?

## Several hosts

Several hosts can watch one repository: each issue is taken by one of them, which keeps it until it is merged or cancelled.
Issues held by a machine that never comes back stay taken until you [free them](/server/reference/troubleshooting#free-an-issue-another-machine-holds).
Update every host that shares a repository: one on an older version also takes what another has.
If you copy the Carrier folder to another machine, [give the copy its own id](/server/reference/files-and-folders#the-id-of-a-machine), or both machines count as one host.

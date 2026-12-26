# Sleep, archive and delete by the clock

> Draft. This page answers: When does a session go to sleep, get archived or get deleted by itself, and what is never deleted?
>
> Draft. To add (0.37.0): The scratch pair: 3 days to archive and 7 to delete by default, no question asked, and the folder goes with the session.
>
> Draft. To add (0.19.0): The folder of a session's worktree is removed by itself once its pull request is merged, or once archived and idle for 14 days. Files git ignores, such as a local `.env`, are lost; `worktreeCleanup` turns it off.
>
> Draft. To add (unreleased): Calls have an age of their own, `callDeleteAfterDays` (30 days), archived or not.

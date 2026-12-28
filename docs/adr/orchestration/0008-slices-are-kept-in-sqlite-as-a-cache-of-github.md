# 0008 - Slices are kept in SQLite as a cache of GitHub, not as authority

- Status: accepted
- Date: 2026-10-21

## Context

The first version of the app shows an epic's slice progress as two numbers, closed out of total, read from GitHub on every poll and kept in memory only ([the macOS app spec](../../specs/macos-app.md)). The new window shows the slices themselves: each one's title, whether it is merged, being worked or waiting, what it waits for, its pull request and when it closed, in a list and a ring. It shows them for an epic that has finished too, and after the engine restarts, when the in-memory list is gone. The engine does not otherwise know the slices exist: Solve's `ship` works them inside one agent execution, and the engine reads only the count. GitHub is the real source, and SQLite is the authority for what Carrier decides ([0002](0002-sqlite-authority-labels-mirror.md)).

## Decision

On every poll, for each running epic, the engine reads its slices with one query (title, state, assignee, what blocks it, pull request number, closing time) and writes them to a table, `epic_slices`, replacing the epic's rows. A finished epic keeps the last list it had. The app reads them through the `epic` request; the counts stay in the snapshot as today.

The table is a cache of GitHub. The engine never uses it to decide anything: not to launch, to stop or to judge an epic. It exists only so the app can show what GitHub said the last time Carrier asked, and the app shows how old that is.

The same table pattern keeps the final pull request's review threads (`epic_review_threads`), read with the pull request block, replaced on each read and served in the `epic` reply, under the same rules.

## Alternatives considered

Keep slices in memory, as the spec said. It costs nothing and stores nothing, but a finished epic or a restart would show only the count, and the design's slice tab would be empty exactly when a person comes back to look at what happened.

The app asks GitHub for the slices itself. It would always be fresh, but the app has no token and ADR 0005 says it only talks to the socket; giving it one spreads a credential.

The engine queries GitHub each time the app asks. No table, but a request per click, slow and rate-limited, and nothing to show when GitHub is unreachable.

## Consequences

One more table and about two points of GitHub's GraphQL budget per running epic per poll, well under the limit for a handful of epics. The list can be as old as the poll interval, and for a finished epic it is frozen at its last read, which is the right thing to show. Because the table is a cache and not an authority, it can be rebuilt or dropped at no cost, and a wrong row can never change what Carrier does. This reverses the spec's line that slice progress is not stored in SQLite, and it changes the glossary entry for slice progress.

## Amendment: when the slices are read

The slices are no longer read only at each poll. The rule that live epics are read every poll stays, and a read also happens when a command of the agent that changes them ends (`gh issue edit`, `gh issue close`, `gh pr create`, `gh pr merge`, `gh pr ready`, `gh pr close`; at most one read per epic every ten seconds) and once a minute for the live epics as a net. The command is only a signal to look: the data still comes from GitHub, so a missed or false detection costs one query or one timer period, never a wrong state.

## Amendment: what the same poll read

The engine may decide with what GitHub answered in the poll that is running, which is also what feeds these caches, and never with what the caches hold.
That is how an epic that ended outside Carrier is found: the state of its final PR comes from the pull request read of that poll and whether the issue is still listed as open from its list of open epics, and GitHub is asked again only for what that poll did not bring (an epic missing from the list may only have lost its label, so it is asked about).

## Amendment: when the pull request is read

The final pull request's block and threads follow the slices: they are no longer read only at each poll.
GitHub says when the pull request changes, through one `gh event listen` per live epic that has one: its state, its head, a conflict, a submitted review, a check suite that ended.
A read also happens when a command of the agent that changes it ends (`git push`, `gh pr create`, `merge`, `ready`, `close`, `reopen`, `edit`, `comment`, `review`, and the `gh api` calls that answer or resolve a thread), when an agent's result is imported, and when a person opens the epic in the app or comes back to it (`refreshEpic`).
Every one of them is only a signal to look, at most one read per epic every ten seconds, and the data still comes from the same query.
A read that finds the pull request merged runs the check that ends the epic at once.
One that finds it closed waits for the poll: a person closes and opens a pull request to run its checks again, and a cancelled epic loses its branches.
Under a rate limit no read of these starts before the time GitHub gave.

A shorter poll was the alternative: it spends GitHub's budget while nothing changes and is still late.
`gh event listen` is a preview of `gh`, only for accounts GitHub has enabled and with a limited number of subscriptions for each account.
Where it does not work the watch ends, the log says why once, it is tried again at the next poll, and the other signals and the poll still read the pull request.
Each watch is a `gh` process of its own that ends after 50 minutes and is started again, so a Forge token never expires in it and one left behind by an engine that was killed goes away.
What no event tells, a comment outside a review or a thread a person resolves on GitHub, is seen when they come back to the app or at the next poll.

# 0112 - The Mac's feed is a list of our own that measures and places its rows in one pass

- Status: proposed
- Date: 2026-12-22

## Context

The conversation of a session was a SwiftUI `ScrollView` over a `LazyVStack`.
The stack knows how tall a row is only after drawing it, and it says so a frame or more later.
Everything the feed does with its position depends on those heights: opening at the end, following what is written, and keeping the person's row still when older ones come in on top.
The view made up for it with waits: opening went to the end three times over 370 ms with the feed hidden, and older rows moved the reader by up to 1,200 pt for about 0.6 s.
The [comparison of `LazyVStack` and `NSTableView`](../../research/lazyvstack-or-nstableview.md) also found the stack drawing nothing on opening for 1 of 14 sets of rows.

The iPhone's feed does not have these problems: a collection view with a layout of our own keeps the person's row in place in the same pass that measures the others.

## Decision

The Mac's feed is a list of our own, `FeedListView`: an `NSScrollView` whose content hosts one SwiftUI view per row, for the rows near the screen only.
Where each row stands is `FeedGeometry`, a plain value in `CarrierCore` with its own tests.
Any change ends in one pass that decides where the feed has to be, measures the rows seen there and places them, before anything is drawn.
Whether the feed follows its end is decided by what the person does (`FeedFollow`), not by how far from the end it happens to be.
The rows stay the SwiftUI views they were.

## Alternatives considered

- Keep the `LazyVStack` and tune its waits: the heights still arrive late, so every wait is a guess that some session breaks.
- `NSTableView`: automatic row heights are also resolved late, and the prototype needed its own correction of the scroll for each change.
- `NSCollectionView` with a layout like the iPhone's: the Mac's collection view does not size its own cells as UIKit's does, so the measuring would be ours anyway, inside a class that also wants to decide it.
- Draw the text of the whole feed ourselves: the most control, and all the cards, menus and accessibility of the rows to write again.

## Consequences

Opening, following, loading older messages and unfolding a card are in place from the first frame, and there are no waits to tune.
We own what the system did: VoiceOver's order of the rows, the fade under the header, the scroll to a row, and letting go of the rows that are far away.
Only rows near the screen exist, as with the lazy stack, so a selection in a row that goes far away is kept only while it has the keyboard.
The iPhone keeps its collection view; the two share the rules of the feed (`FeedItems`) and not yet the geometry.

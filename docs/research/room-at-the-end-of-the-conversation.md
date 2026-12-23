# Room at the end of the conversation, under a floating dock

Spike of #2131 (epic #2129, [chat composer](../specs/chat-composer.md), story 5), 2026-12-22.
The Mac's feed is no longer the `LazyVStack` measured here: how its list leaves the room is in [chat](../macos/chat.md#the-session-cache) ([0112](../adr/app/0112-the-macs-feed-is-a-list-of-our-own-that-measures-and-places-its-rows-in-one-pass.md)).
The question: can the conversation get room at its end, so that what floats over it covers no message for good, while no message in view moves?

**Yes, on both platforms.**
The throwaway code is not merged; what follows is what it did.

## How it was measured

A throwaway harness grew a room of 160 pt at run time and compared where every row in view was before and after.
On the Mac the dev build ran `--fixture --fixture-long-transcript --fixture-long-chat-rounds 20 --fixture-open-session` (and `--fixture-long-chat-streams` for new output), reading each row's global frame.
On the iPhone simulator (iPhone 18 Pro) the app ran `--fixture --fixture-session "Long conversation"` (and "Streamed in a long conversation"), reading each visible cell's frame in window coordinates.

| Case, room grows by 160 pt | Mac | iPhone |
| --- | --- | --- |
| Following the output | 0 pt | 0 pt |
| Scrolled up | 0 pt | 0 pt |
| Then scrolled to the end | last row ends 17 pt above the dock | last row ends 12 pt above the dock |
| Then new output, following | follows, last row above the dock | follows, last row above the dock |
| Then new output, scrolled up | 0 pt | not measured (not following, so nothing sets the offset) |
| Room goes, not at the end | 0 pt | 0 pt |
| Room goes, at the very end | **moves down 160 pt** | **moves down 160 pt** |

The last line is not avoided by either way: the content is shorter and the scroll view cannot stay past its end.

## Mac

The feed is a `ScrollView` over a `LazyVStack` in `macos/Sources/Carrier/Features/Chat/ConversationView.swift`, with the box as `.safeAreaInset(edge: .bottom)`.

The way that works is three changes there:

1. The room is padding inside the scrolled content.
2. While there is room, the anchor for size changes is `.top`, so a taller content does not move the offset.
3. `model.atEnd` does not count the room, so the feed goes on following.

```swift
ScrollView {
    LazyVStack { ... }
        .scrollTargetLayout()
        .padding(.horizontal, Tokens.Space.s40).padding(.vertical, Tokens.Space.s16)
        .padding(.bottom, dockRoom)
        ...
}
.defaultScrollAnchor(followsOutput ? .bottom : nil)
.defaultScrollAnchor(.top, for: .alignment)
.defaultScrollAnchor(dockRoom > 0 ? .top : (followsOutput ? .bottom : nil), for: .sizeChanges)
...
.onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - 24 - dockRoom } action: { _, atEnd in model.atEnd = atEnd }
...
.overlay(alignment: .bottom) { dock }      // before the box's safeAreaInset, so it sits over the box
.safeAreaInset(edge: .bottom, spacing: Tokens.Space.none) { box }
```

`dockRoom` and the new anchor may change in the same update.
New output still takes the feed to the end, room included, through `model.scrolls` and `ScrollsToEnd` (`ConversationScroll.swift`), which needs no change.
While there is room, content that grows without the model counting a scroll (a card the person opens) no longer drags the feed with it.
The box growing is not affected by the size-change anchor: it moves the rows as it does today.

### Tried and failed

- `.contentMargins(.bottom, room, for: .scrollContent)`: the scroll view takes it as an inset (the container gets shorter), and following moved 160 pt with either anchor.
- `.safeAreaPadding(.bottom, room)`: the same inset, 160 pt while following (20 pt with the `.top` anchor).
- The padding with today's `.bottom` anchor: following moved 160 pt.

### A thing to know when checking it

Right after a programmatic `scrollPosition.scrollTo(y:)`, the first relayout of any size moves the rows 76 pt: the lazy stack settling the heights it had estimated.
It did the same for a room of 1 pt and for the box growing, and never a second time, so it is not the room.

## iPhone

The feed is `FeedController`'s `UICollectionView` with `FeedLayout` (`ios/Carrier/Chat/Feed/`), with `contentInsetAdjustmentBehavior = .never` and its own `contentInset`.

The way that works: the room is added to the bottom `contentInset`, and the feed does not stick to the end just because the room changed.
It sticks again when the end moves for another reason (new output, the keyboard, a row measured).

```swift
private var heldEnd: CGFloat?
var room: CGFloat = 0 {
    willSet { if following { heldEnd = endOffset - room } }
    didSet { if onScreen { apply(insets) } }
}

private func apply(_ given: UIEdgeInsets) {
    var now = given
    now.bottom += room
    ...
}

var isAtEnd: Bool { collection.contentOffset.y >= endOffset - room - Tokens.Space.s24 }

private func stickIfFollowing() {
    if let heldEnd {
        if abs(endOffset - room - heldEnd) < 0.5 { return }
        self.heldEnd = nil
    }
    ...
}
```

`willSet` matters: setting `contentInset` calls `adjustedContentInsetDidChange`, which calls `stickIfFollowing` before `didSet` ends.
The room is the dock's height, kept apart from `insets` and handed to the controller through `FeedRepresentable` (`Chat/ChatFeed.swift`).
The pill (`scrollToEnd`) sets the offset itself, so it goes to the end with the room.

### Tried and failed

Adding the room to the inset and nothing else: following moved 160 pt, because `stickIfFollowing` goes to the new end.
Scrolled up, that already moved nothing.

## Not covered

- An animated change of the room.
- A finger's drag that ends inside the room, and the keyboard coming while there is room.
- The subagent views, which have their own scroll views.

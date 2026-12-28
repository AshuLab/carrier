# web/src/core/chat

The chat of a session. The message box it shares with a new one is in [`message/`](../message/AGENTS.md).

- `chat/`: `conversation.ts` is one session's transcript, its approvals and options, and what the person does (answer, stop, fork, change its agent, go on with a preparation or cancel it); `message-box.ts` is where the next message is written, queued, steered and sent from, with `box-draft.ts` (the copy the host keeps until it is sent) and `next-agent.ts` (who gets it and with what options).
  `json-message.ts` reads a message that is one JSON object as a report, `text-parts.ts` cuts the text at its `<details>`, and `turn-markers.ts` is a long conversation as its turns.
  `pages.ts` reads the HTML pages an agent shows and says which of their links may be asked about.
  `look.ts` is what the Chat page of Settings changes of what is shown.
  `conversations.ts` has the ones in use: one that leaves the screen is followed until what waits in its box is sent and what is written is saved.
  `background.ts` is what a conversation left going: subagents, processes, runs and the sessions it created.
- `chat/feed/`: a transcript as the rows a chat shows, the same as the apps'. Rows (`rows.ts`) say what happened and never words.
  `feed.ts` makes them, with the calls and subagents (`calls.ts`) and what was handed to other sessions (`handed.ts`); `launched.ts` has the subagents at every depth and the work of one; `preparations.ts` and `around.ts` are what is shown around them.

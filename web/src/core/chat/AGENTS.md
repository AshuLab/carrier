# web/src/core/chat

The chat of a session, and the message box it shares with a new one (`../message/`).

- `message/`: what a message is made of and what a box does with it, for the chat and for a new session: the words (`composing.ts`: `/`, `@`, quotes and what the button does), the files and folders (`attachments.ts`; `sent.ts` reads the ones of a message that was sent), the long texts pasted in it (`pasted.ts`), where a quote came from (`quote-source.ts`), what the menu of an agent shows (`agent-menu.ts`), the messages sent before (`recall.ts`) and the ones put aside (`aside.ts`), the models and reasoning (`agent-options.ts`) and what turns them into a draft (`drafts.ts`).
- `chat/`: `conversation.ts` is one session's transcript, its approvals and options, and what the person does (answer, stop, fork, change its agent, go on with a preparation or cancel it); `message-box.ts` is where the next message is written, queued, steered and sent from, with `box-draft.ts` (the copy the host keeps until it is sent) and `next-agent.ts` (who gets it and with what options).
  `json-message.ts` reads a message that is one JSON object as a report, `text-parts.ts` cuts the text at its `<details>`, and `turn-markers.ts` is a long conversation as its turns.
  `pages.ts` reads the HTML pages an agent shows and says which of their links may be asked about.
  `look.ts` is what the Chat page of Settings changes of what is shown.
  `conversations.ts` has the ones in use: one that leaves the screen is followed until what waits in its box is sent and what is written is saved.
  `background.ts` is what a conversation left going: subagents, processes, runs and the sessions it created.
- `chat/feed/`: a transcript as the rows a chat shows, the same as the apps'. Rows (`rows.ts`) say what happened and never words.
  `feed.ts` makes them, with the calls and subagents (`calls.ts`) and what was handed to other sessions (`handed.ts`); `launched.ts` has the subagents at every depth and the work of one; `preparations.ts` and `around.ts` are what is shown around them.

# HTML pages in the conversation

An agent shows the person an HTML page (a chart, a mockup, a report) with `html_show`, a tool of the sessions MCP ([the MCP](sessions-mcp-engine.md)).

## The tool

`html_show { title, path }` or `html_show { title, html }`: `path` is an `.html` file of the host, absolute or relative to the session's folder.
It acts as the session, so a delegated session, whose answer goes to its parent, does not have it; a voice call has it and is not told of it.
Carrier gives no style, no variables and no guide: the look of the page is the agent's.
It is a tool and not a fenced block, so a page is never confused with code the agent quotes, and a file that exists can be shown.

## What the host keeps

The host copies the page to `sessions/data/<session>/pages/<id>.html` (`src/sessions/pages.ts`), so the file it came from can change or go, and stores a `page` event `{ page, title }`.
The copy goes when the session is deleted.
It is kept as it was written, not redacted: it is a file of the person's, as an attachment is.
A page is at most 5 MiB.
One whose script or stylesheet comes from an address or a file is refused with that address, so the agent puts it inside instead of showing a broken page.

`sessionPage { sessionId, page }` answers `{ data }`, the page in base64, or is refused with `page.missing`.

## How the apps draw it

`PageCard` and `WebPage` (`CarrierUI/Feed`) draw it on the Mac and the iPhone with the system's `WKWebView`: as tall as its content up to 600 points, and large with Expand.

The page is served to the web view with a `Content-Security-Policy` (`WebPage.policy`): its scripts run in an origin of their own, with no network, no storage, no frames and no forms.
A page is written by an agent that may have read anything, so with a network it could send that out.
It cannot navigate: only its own load and jumps inside it are allowed.
A link opens in the browser when the person clicks it (`isTrusted`), never when a script does.
`WebPageTests` checks that each way out is refused.

## Not done

- The agent does not see how its page came out.
- The page does not follow the app's theme unless the agent writes it to follow the system's (`prefers-color-scheme`).
- `carrier chat` says the title of the page and does not open it.

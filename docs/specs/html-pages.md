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
It is kept as it was written but for a UTF-8 mark (BOM) at its start, without which Safari reads the accents of a file that declares no charset wrong, and not redacted: it is a file of the person's, as an attachment is.
A page is at most 5 MiB.
One whose script or stylesheet comes from an address or a file is refused with that address, so the agent puts it inside instead of showing a broken page.
So is one that imports from an address, or maps an import to one.
It is a help for the agent and not the isolation, which is the app's, so in doubt a page passes: a stylesheet's `@import` is not looked for.

`sessionPage { sessionId, page }` answers `{ data }`, the page in base64, or is refused with `page.missing`.

## How the apps draw it

`PageCard` and `WebPage` (`CarrierUI/Feed`) draw it on the Mac and the iPhone with the system's `WKWebView`: as tall as its content up to 600 points, and large with Expand.

The page is served to the web view with a `Content-Security-Policy` (`WebPage.policy`): its scripts run in an origin of their own, with no network, no storage, no frames and no forms.
The policy does not cover everything, so three more things close what it leaves (the first two were seen to leave; the third is a precaution):

- WebRTC, which reaches any server from a script, is deleted before the page's scripts run.
- `preconnect` and `dns-prefetch` links, which connect or look a name up, are refused by a list of content rules; a page is not loaded until the list is in place, and says it could not be drawn, with Try again, if the list cannot be made.
- `X-DNS-Prefetch-Control: off` keeps the names of the page's links from being looked up.

A page is written by an agent that may have read anything, so with a network it could send that out.
It cannot navigate: only its own load and jumps inside it are allowed.
A link that the person clicks (`isTrusted`, never a script's click) asks first, with its host and its address: the page can dress a link as a button and put what it knows in the address.
The address is shown whole, and one over 2,000 characters does not open: a cut one could hide what it carries.
The menu of a link only copies, on the Mac and the iPhone, and there is no preview: the system's own menu loads, shares or downloads the address past every rule above.
`WebPageTests` checks that each way out is refused, against a port of the loopback.

The page is always read in standards mode (a doctype goes before it), as in quirks mode its body is as tall as the view and the row could not shrink.
A viewport of the device's width goes before it too, as without one a phone draws the page 980 px wide and shrinks it; the page's own wins.
A page that grows only as much as its view did (`100vh` and a margin) is not followed, and each web view measures from the same 240 points (`PageSpace`), or the row would grow each time it came back.

## In the browser

On the Mac, a page of a session of This Mac has "Open in the browser" beside Expand and in the large view (`PageBrowserButton`).
It opens the host's copy (`ConversationModel.file(of:)`) in the default browser, and is there only while that file can be read: a session of another host and the iPhone do not have it.
The browser opens the file as it is, without the policy and the rules above, so the page has a network there: an alert says so and asks before it opens.

## Not done

- A page of `height: 100%` whose content shrinks leaves its row as tall as it was.
- Nothing limits how many pages a session keeps: they go with it.
- The agent does not see how its page came out.
- The page does not follow the app's theme unless the agent writes it to follow the system's (`prefers-color-scheme`).
- `carrier chat` says the title of the page and does not open it.

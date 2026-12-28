import { z } from 'zod';
import { defineTool } from '../mcp.ts';
import { chatCaps } from '../transcript.ts';

/** Fits the MCP's body of 1 MiB even with every character escaped (6 bytes). */
const MAX_HTML = 170_000;

export const htmlShow = defineTool({
  name: 'html_show',
  description:
    'Shows the person an HTML page inside this chat: a chart, a mockup, a report. It is for the person: nothing of it comes back to you. ' +
    `Pass path, an .html file of this machine (absolute, or relative to the session's folder), or html, the page itself for a short one (${MAX_HTML} characters at most); and a short title. A copy is kept, so the file can change or go. ` +
    'The page\'s scripts run, but it has no network and no files beside it: put every style, script and image inside it (images as data: URIs). ' +
    'It stands in the conversation as tall as its content, up to 600 px on a Mac, and opens large; it is also seen on a phone, so let it be narrow. Do not repeat in your answer what the page says.',
  access: 'actsAsSession',
  // no refinement can say "one of the two" in the JSON schema, so the words of the refusal do
  input: z
    .strictObject({ title: z.string().trim().min(1).max(chatCaps.title), path: z.string().min(1).max(4096).regex(/\.html?$/i, 'must be an .html file').optional(), html: z.string().min(1).max(MAX_HTML, 'too long: write it to a file and pass path').optional() })
    .refine((args) => (args.path === undefined) !== (args.html === undefined), { message: 'pass either path or html' }),
  handler: async ({ title, path, html }, { sessionId, sessions }) => {
    await sessions.showPage(sessionId, title, path === undefined ? { html: html! } : { path });
    return { shown: true };
  },
});

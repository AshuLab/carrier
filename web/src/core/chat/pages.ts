import type { HostConnection } from '../../../../src/client/host/host.ts';

const MOST = 32 * 1024 * 1024;
/** The pages read last, the oldest first, so that one that is seen again or opens large is not asked for again. */
const kept = new Map<string, string>();

/** The HTML of a page an agent showed. */
export async function pageHtml(host: HostConnection, sessionId: string, page: string): Promise<string> {
  const known = kept.get(page);
  const html = known ?? new TextDecoder().decode(Uint8Array.from(atob((await host.ask('sessionPage', { sessionId, page })).data), (one) => one.charCodeAt(0)));
  kept.delete(page);
  kept.set(page, html);
  let size = kept.values().reduce((sum, { length }) => sum + length, 0);
  for (const [oldest, { length }] of kept) {
    if (size <= MOST) break;
    kept.delete(oldest);
    size -= length;
  }
  return html;
}

/** The host's copy, to open it in the browser of its own machine. */
export const pageFile = (carrierFolder: string, sessionId: string, page: string) => `${carrierFolder}/sessions/data/${sessionId}/pages/${page}.html`;

/** Read in standards mode, as one with no doctype is as tall as its view and could not shrink, and as wide as its view; what the page says of itself wins. */
export const pageDocument = (html: string) => `<!doctype html><meta name="viewport" content="width=device-width, initial-scale=1">${html}`;

const MOST_ADDRESS = 2000;
/** Where a link of a page leads; undefined when it is no address of the web. One too long to be shown whole does not open: what is cut could hide what it carries. */
export function pageLink(link: unknown): { url: string; host: string; fits: boolean } | undefined {
  const url = typeof link === 'string' ? URL.parse(link) : null;
  return url !== null && /^https?:$/.test(url.protocol) ? { url: url.href, host: url.host, fits: url.href.length <= MOST_ADDRESS } : undefined;
}

/** As tall as its content, between a line and what still leaves the conversation in sight. */
export const pageHeight = (height: number) => Math.min(Math.max(Math.ceil(height), 40), 600);

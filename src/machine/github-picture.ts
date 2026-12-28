// The public picture of a bot of Agent Forge (a GitHub App) or of a login, for a page that asks nothing of other sites. It is only a help to tell
// the roles apart: with no picture their letters stay, and no error is said.

const kinds = ['image/png', 'image/jpeg', 'image/gif', 'image/webp'];
const LARGEST = 2_000_000;
const AGAIN_MS = 600_000;
export type PictureOf = { appId: string } | { login: string };

async function read(url: string): Promise<string | null> {
  const reply = await fetch(url, { redirect: 'error', signal: AbortSignal.timeout(10_000) });
  const kind = reply.headers.get('Content-Type')?.split(';')[0] ?? '';
  if (reply.ok === false || kinds.includes(kind) === false || reply.body === null) return null;
  const parts: Uint8Array[] = [];
  let size = 0;
  for await (const part of reply.body) {
    size += part.length;
    if (size > LARGEST) return null;
    parts.push(part);
  }
  return `data:${kind};base64,${Buffer.concat(parts).toString('base64')}`;
}

/** Each picture is asked once while this runs; one that did not come, again after ten minutes. */
export function githubPictures(now = Date.now) {
  const asked = new Map<string, { picture: Promise<string | null>; failedAt?: number }>();
  return (of: PictureOf): Promise<string | null> => {
    const place = 'appId' in of ? `in/${of.appId}` : of.login.toLowerCase();
    const before = asked.get(place);
    if (before && (before.failedAt === undefined || now() - before.failedAt < AGAIN_MS)) return before.picture;
    const one: { picture: Promise<string | null>; failedAt?: number } = { picture: read(`https://avatars.githubusercontent.com/${place}?s=192`).catch(() => null) };
    asked.set(place, one);
    void one.picture.then((picture) => {
      if (picture === null) one.failedAt = now();
    });
    return one.picture;
  };
}

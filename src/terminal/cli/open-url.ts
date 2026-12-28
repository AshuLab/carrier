import { spawn } from 'node:child_process';

// Only GitHub issue and PR pages, whatever the row says: the URL goes to `open`, which would take anything.
const githubPage = /^https:\/\/github\.com\/[\w.-]+\/[\w.-]+\/(issues|pull)\/\d+$/;
/** Opens a GitHub issue or PR page in the browser. */
export function openUrl(url: string) {
  if (!githubPage.test(url)) return;
  spawn('open', [url], { stdio: 'ignore', detached: true }).on('error', () => {}).unref(); // macOS; where `open` is missing nothing happens
}

/** Opens the page of `carrier web` with a one-use code, and returns its link. The code goes after the `#`, which a browser never sends. */
export function openWebPage(port: number, code: string): string {
  const url = `http://127.0.0.1:${port}/#code=${code}`;
  spawn(process.platform === 'darwin' ? 'open' : 'xdg-open', [url], { stdio: 'ignore', detached: true }).on('error', () => {}).unref();
  return url;
}

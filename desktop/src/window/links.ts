/** Where an address opens: the page in this window, the web in the person's browser, and anything else (a file, another app's scheme) nowhere, since an agent can write a link. */
export function placeOf(address: string, page: string): 'page' | 'browser' | 'nowhere' {
  const url = URL.canParse(address) ? new URL(address) : undefined;
  if (url === undefined) return 'nowhere';
  if (url.origin === page) return 'page';
  return url.protocol === 'https:' || url.protocol === 'http:' ? 'browser' : 'nowhere';
}

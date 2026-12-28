import { expect, test, vi } from 'vitest';
import type { HostConnection } from '../../../../src/client/host/host.ts';
import { pageHeight, pageHtml, pageLink } from './pages.ts';

test('a page is asked for once, and its words are read as written', async () => {
  const ask = vi.fn(async () => ({ data: Buffer.from('\uFEFF<p>ñ</p>').toString('base64') }));
  const host = { ask } as unknown as HostConnection;
  expect([await pageHtml(host, 's', 'a'), await pageHtml(host, 's', 'a')]).toEqual(['<p>ñ</p>', '<p>ñ</p>']); // with no mark before it
  expect(ask).toHaveBeenCalledExactlyOnceWith('sessionPage', { sessionId: 's', page: 'a' });
});

test('a link is shown whole or does not open, and only one of the web', () => {
  expect(pageLink('https://a.example/x?y=1')).toEqual({ url: 'https://a.example/x?y=1', host: 'a.example', fits: true });
  expect(pageLink(`https://a.example/${'x'.repeat(2000)}`)!.fits).toBe(false);
  for (const link of ['javascript:1', 'file:///etc/hosts', 'data:text/html,x', 'x', 3, undefined]) expect(pageLink(link)).toBeUndefined();
});

test('a page is as tall as its content, up to a limit', () => {
  expect([3, 240.2, 9000].map(pageHeight)).toEqual([40, 241, 600]);
});

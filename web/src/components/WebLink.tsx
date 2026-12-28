import { ArrowUpRightIcon } from '@/components/icons';
import type { ReactNode } from 'react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';

/** An address of another machine is opened only when it is one of the web. */
export const webAddress = (url: string | null | undefined) => (url && URL.canParse(url) && /^https?:$/.test(new URL(url).protocol) ? url : undefined);

/** Something that opens in the browser, as a button or, among words, as a tag. With no good address there is no button, and the tag is only words. */
export function WebLink({ to, asTag, title, children }: { to: string | null | undefined; asTag?: boolean; title?: string; children: ReactNode }) {
  const href = webAddress(to);
  if (href === undefined) return asTag ? <Badge variant="secondary">{children}</Badge> : null;
  const link = <a href={href} target="_blank" rel="noreferrer noopener" title={title ?? href} />;
  if (asTag) return <Badge variant="secondary" render={link}>{children}<ArrowUpRightIcon /></Badge>;
  return <Button variant="outline" size="sm" nativeButton={false} render={link}>{children}<ArrowUpRightIcon /></Button>;
}

import { AccountMark } from '@/components/AccountMark';
import type { ReactNode } from 'react';
import { Badge } from '@/components/ui/badge';

/** Who asks, by the marks of their tools. */
export const AskerTag = ({ harnesses, children }: { harnesses: string[]; children: ReactNode }) => (
  <Badge variant="secondary">{harnesses.map((harness, at) => <AccountMark key={at} account={{ name: harness, harness }} className="size-3!" />)}{children}</Badge>
);

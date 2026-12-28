import { AccountMark } from '@/components/AccountMark';
import { MonitorIcon } from '@/components/icons';
import { Tile } from '@/components/Tile';

/** The mark of a provider beside a line; the local servers are a computer. */
export const ProviderTile = ({ provider }: { provider: string }) => <Tile className="size-5.5 rounded-[7px] text-foreground">{provider === 'local' ? <MonitorIcon className="size-3.5 text-muted-foreground" /> : <AccountMark account={{ name: provider, harness: provider }} className="size-3.25!" />}</Tile>;

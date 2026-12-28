/// <reference types="vite/client" />
import { cn } from 'cn';
import { BotIcon } from './icons.tsx';
import { markOf } from './marks.ts';
import { isColor, tintOf } from './tones.ts';

const files = import.meta.glob<string>('../../../apple/Sources/CarrierCore/Resources/ProviderIcons/*.svg', { query: '?raw', import: 'default', eager: true });
const masks: Record<string, string> = Object.fromEntries(Object.entries(files).map(([path, svg]) => [path.slice(path.lastIndexOf('/') + 1, -'.svg'.length), `url("data:image/svg+xml,${encodeURIComponent(svg)}")`]));
type Account = { name: string; harness: string; label?: string; icon?: string; color?: string };

/** An account by the icon the person gave it, or by the mark of its agent. */
export function AccountMark({ account: { name, harness, label, icon, color }, className }: { account: Account; className?: string }) {
  const Icon = markOf(icon);
  const mask = masks[harness === 'agy' ? 'antigravity' : harness];
  const look = cn('size-3.5! shrink-0', isColor(color) && 'text-(--tint) dark:text-(--tint-dark)', className);
  const style = isColor(color) ? tintOf(color) : undefined;
  if (Icon) return <Icon aria-hidden className={look} style={style} />;
  if (icon === 'letter') return <span aria-hidden className={cn(look, 'text-center text-[0.625rem] leading-3.5 font-semibold')} style={style}>{(label ?? name).slice(0, 1).toUpperCase()}</span>;
  if (mask === undefined) return <BotIcon aria-hidden className={look} style={style} />;
  return <span aria-hidden className={cn(look, 'bg-current mask-contain mask-center mask-no-repeat')} style={{ ...style, maskImage: mask }} />;
}

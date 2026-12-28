import { markOf } from './marks.ts';
import { isColor, tintOf } from './tones.ts';

/** How an icon and a color are seen beside their name in a `ChoiceSelect` or a `MarkGrid`. */
export function iconMark(name: string) {
  const Icon = markOf(name);
  return Icon && <Icon aria-hidden className="size-4 shrink-0" />;
}
export const colorMark = (name: string) => isColor(name) && <span aria-hidden className="size-4 shrink-0 rounded-full bg-(--tint) dark:bg-(--tint-dark)" style={tintOf(name)} />;
/** No color of its own. */
export const noColorMark = <span aria-hidden className="size-4 shrink-0 rounded-full border-2 border-muted-foreground/60" />;

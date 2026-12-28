import type { Preferences } from '../../../../src/client/preferences/preferences.ts';

/** How the window is laid out, as the person chose: its panels as cards or resting on it, and the sidebar with a color of its own or the window's. */
export function windowLayout({ 'appearance.cards': cards, 'appearance.cardBorder': border, 'appearance.sidebarSolid': solid }: Preferences, hasPicture: boolean) {
  return {
    variant: cards ? (solid ? 'floating' as const : 'inset' as const) : 'sidebar' as const,
    window: [
      'h-svh bg-(--window) [--bar:2.75rem] [--bar-top:0px]', // the bar's middle is the one of the window's buttons (`desktop/src/window/main-window.ts`)
      // see-through, the sidebar shows the window; the cards then stand on the sidebar's color
      cards && solid === false ? '[--window:var(--sidebar)]' : '[--window:var(--background)]',
      // the quiet texts are told apart from a picture too
      hasPicture && 'bg-transparent [--muted-foreground:color-mix(in_oklab,var(--foreground)_75%,transparent)] has-data-[variant=inset]:bg-transparent',
      cards && 'max-md:[--bar:3.25rem] max-md:[--bar-top:0.5rem] md:[--card-gap:0.5rem]', // a card's margin is over it and beside it
    ],
    sidebar: [
      solid === false && '*:data-[slot=sidebar-inner]:bg-transparent',
      cards && solid && '*:data-[slot=sidebar-inner]:rounded-xl',
      cards && solid && border === false && '*:data-[slot=sidebar-inner]:ring-0',
      cards === false && solid === false && 'border-transparent!',
    ],
    page: [
      'min-h-0 min-w-0 overflow-hidden',
      hasPicture && (cards ? 'bg-background/40' : 'bg-transparent'),
      cards && solid && 'md:m-2 md:ml-0 md:rounded-xl md:shadow-sm md:peer-data-[state=collapsed]:ml-2',
      cards && border && 'md:border',
    ],
  };
}

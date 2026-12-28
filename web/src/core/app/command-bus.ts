import type { Commands } from './commands.ts';

/** The commands of the page for what is outside of it: the menus of the desktop app. Nothing runs while the page has none, as in the first run. */
export function commandBus() {
  let commands: Commands = {};
  return {
    offer: (now: Commands) => {
      commands = now;
      return () => {
        if (commands === now) commands = {};
      };
    },
    run: (command: keyof Commands) => commands[command]?.(),
  };
}
export type CommandBus = ReturnType<typeof commandBus>;

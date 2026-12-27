const names: Record<string, string> = { mod: 'CommandOrControl', ctrl: 'Control', alt: 'Alt', shift: 'Shift', arrowup: 'Up', arrowdown: 'Down', space: 'Space', escape: 'Escape' };

/** The keys as the page writes them, `mod+alt+k`. One with no modifier, or only ⇧, would take a letter from every app. */
export const globalCombo = /^(?=.*(?:mod|ctrl|alt)\+)(?:(?:mod|ctrl|alt|shift)\+)+(?:[a-z0-9[\].,/;'\\=-]|space|arrowup|arrowdown)$/;
export const acceleratorOf = (combo: string): string => combo.split('+').map((part) => names[part] ?? part.toUpperCase()).join('+');

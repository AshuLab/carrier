import type { CSSProperties } from 'react';
import { semantic } from '../../../design/tokens.json';

const { projectColor, projectColorSwatch, projectColorText, projectIcon } = semantic;
/** The colors a project, a host or an account can be given, in the order they are offered. */
export const colorNames = ['red', 'orange', 'yellow', 'lime', 'green', 'teal', 'blue', 'purple', 'fuchsia', 'pink', 'mint', 'cyan', 'indigo', 'brown', 'gray'] as const;
export type ColorName = (typeof colorNames)[number];
export const isColor = (name: string | undefined): name is ColorName => colorNames.includes(name as ColorName);

/** Behind white letters. */
export const fillOf = (name: ColorName) => projectColor[name];
/** The ones a project has while nobody chose one. */
export const projectFills = Object.values(projectIcon);
/** Sets `--tint` and `--tint-text` for the light look, and the same with `-dark` for the dark one. */
export const tintOf = (name: ColorName) => ({
  '--tint': projectColorSwatch[name].light, '--tint-dark': projectColorSwatch[name].dark, '--tint-text': projectColorText[name].light, '--tint-text-dark': projectColorText[name].dark,
}) as CSSProperties;

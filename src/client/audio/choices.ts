import type { AudioSide, AudioUse } from './devices.ts';
import type { Preferences } from '../preferences/preferences.ts';

/** A device the person picked, with its name to say which one is missing while it is not connected. */
export type AudioChoice = { id: string; name: string };

/** As it is kept: the id, a line break and the name. */
export const choiceText = ({ id, name }: AudioChoice) => `${id}\n${name}`;
export const choiceOf = (text: string): AudioChoice | undefined => {
  const at = text.indexOf('\n');
  return at < 1 ? undefined : { id: text.slice(0, at), name: text.slice(at + 1) };
};

/** The microphone or the speaker of a use: the shared one, or the use's own once they are apart, which is the shared one until it is picked. Undefined is the system's. */
export function audioChoice(preferences: Preferences, side: AudioSide, use: AudioUse): AudioChoice | undefined {
  const own = preferences['audio.shared'] ? undefined : preferences[`audio.${use}.${side}`];
  return choiceOf(own ?? preferences[`audio.${side}`]);
}

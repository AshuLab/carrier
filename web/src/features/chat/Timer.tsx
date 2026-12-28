import { useNow } from '@/hooks/use-now';
import { durationWords } from './figures.ts';

/** The time that passed, counted while it is on screen. */
export const Timer = ({ since }: { since: number }) => durationWords(Math.max(0, useNow() - since));

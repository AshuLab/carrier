import type { ListHost } from '../sessions/lists.ts';
import type { EpicKey, Snapshot } from '../fleet/epics/rows.ts';
import type { Standing } from '../fleet/standing.ts';
import type { AwakeState } from '../keep-awake/keep-awake.ts';
import type { Preferences } from '../preferences/preferences.ts';
import type { SessionRow } from '../sessions/rows.ts';

/** What the tray is drawn from. */
export type TrayFacts = {
  rows: SessionRow[];
  /** This machine first. */
  hosts: ListHost[];
  /** Hosts whose sessions are not counted. */
  muted: string[];
  /** The host a new session goes to has scratch ones. */
  offersScratch: boolean;
  fleet: {
    /** `connecting` while nobody knows yet whether it runs. */
    is: 'connecting' | 'stopped' | 'starting' | 'running' | 'otherVersion';
    standing: Standing;
    /** What it says while it runs. */
    snapshot?: Snapshot;
  };
  awake: AwakeState;
  preferences: Preferences;
  locale: string;
};

export type TrayActions = {
  openSession: (hostId: string, sessionId: string) => void;
  openEpic: (epic: EpicKey) => void;
  newSession: () => void;
  newScratch: () => void;
  awakeFor: (minutes: number) => void;
  toggleAwake: () => void;
  setPaused: (paused: boolean) => void;
  checkNow: () => void;
  startOrStop: () => void;
  openSettings: (page?: 'keepAwake') => void;
};

import { existsSync } from 'node:fs';
import { carrierHome, engineConfigPathOf } from '../config/places.ts';
import { runDoctor, type Check, type DoctorDeps } from '../doctor/doctor.ts';
import { CliError, InvalidConfig } from '../terminal/cli/cli-error.ts';
import { loadConfigFile } from '../terminal/cli/config-file.ts';
import { ChatRefused } from './runner.ts';
import type { ChatControls } from './server.ts';

/** Longest a doctor run may take before the request is refused: each probe has its own limit (a login 20 s, Antigravity 30 s), and a setup with several repos asks GitHub a few times for each. */
export const DOCTOR_LIMIT_MS = 120_000;

/** Raised from `onStart` when the limit has passed: the run stops before its next check instead of going on for nobody. */
class OutOfTime extends Error {}

/**
 * `listDoctorChecks`: the checks `carrier doctor --json` prints, run on the host with the same `runDoctor` and the same loading of `engine.json` (the watched repos need not be projects: the doctor reports those itself).
 * Answers `{ checks }` as that command prints them (`name`, `status`, and the words and codes of `detail` and `fix`); the exit code is not carried, a client reads `status`.
 * Refused in words, with a code: `doctor.notSetUp` (no `engine.json`: Carrier is not set up there), `doctor.configInvalid` (`path` of the first problem; the checks cannot be run on a config the engine would not load) and `doctor.timedOut` (`seconds`).
 * Asked again while a run is going on, it shares that run: the checks mint tokens and ask GitHub, so two clients do not run them twice at once.
 */
export const doctorRequests = (folder = carrierHome(), overrides: Partial<DoctorDeps> = {}, limitMs = DOCTOR_LIMIT_MS): Pick<ChatControls, 'listDoctorChecks'> => {
  let running: Promise<{ checks: Check[] }> | undefined;
  const run = async () => {
    if (existsSync(engineConfigPathOf(folder)) === false) throw new ChatRefused('doctor.notSetUp', `Carrier is not set up on this host: ${engineConfigPathOf(folder)} is not there, so there is nothing to check`, {});
    let config;
    try {
      config = loadConfigFile(engineConfigPathOf(folder), folder, false);
    } catch (error) {
      if (error instanceof CliError === false) throw error;
      const path = error instanceof InvalidConfig ? (error.errors[0]?.path ?? '(root)') : '(file)';
      throw new ChatRefused('doctor.configInvalid', error.lines.join('\n'), { path });
    }
    let expired = false;
    let timer: NodeJS.Timeout | undefined;
    const late = new Promise<never>((_, reject) => {
      timer = setTimeout(() => {
        expired = true;
        reject(new ChatRefused('doctor.timedOut', `The checks did not finish in ${limitMs / 1000} seconds`, { seconds: limitMs / 1000 }));
      }, limitMs);
    });
    const checks = runDoctor(config, folder, overrides, () => {}, () => {
      if (expired) throw new OutOfTime();
    });
    checks.catch(() => {}); // the run that lost the race ends on its own: its failure was answered by the refusal
    try {
      return { checks: await Promise.race([checks, late]) };
    } finally {
      clearTimeout(timer);
    }
  };
  return {
    listDoctorChecks: () => {
      running ??= run().finally(() => (running = undefined));
      return running;
    },
  };
};

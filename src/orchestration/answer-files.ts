import { randomUUID } from 'node:crypto';
import { copyFileSync, mkdirSync, realpathSync, rmSync, statSync } from 'node:fs';
import { basename, isAbsolute, join, sep } from 'node:path';
import { createScopedLogger } from '@ashulab/universal-logger';
import { MAX_ATTACHMENT_BYTES } from '../sessions/attachment-uploads.ts';
import { ResumeRefused } from './resume-refused.ts';

const log = createScopedLogger('answers');
const refusedFile = () => new ResumeRefused('resume.answerFileRefused', 'answer file not accepted');

/**
 * Copies the files of an answer into `<state>/answers/<uuid>/<n>/<name>`. Only a regular file whose real path is inside the sessions service's
 * `pending` folder is accepted. A failure leaves nothing behind; its own words are dropped because they name the file.
 */
export function copyAnswerFiles(paths: string[], pendingDir: string, stateDir: string): { folder: string; files: string[] } {
  const folder = join(stateDir, 'answers', randomUUID());
  try {
    const pending = realpathSync(pendingDir);
    const files = paths.map((path, i) => {
      const real = isAbsolute(path) ? realpathSync(path) : '';
      const stat = real.startsWith(pending + sep) ? statSync(real) : undefined;
      if (!stat?.isFile()) throw refusedFile();
      if (stat.size > MAX_ATTACHMENT_BYTES) throw new ResumeRefused('resume.answerFileTooLarge', 'answer file too large');
      const into = join(folder, String(i));
      mkdirSync(into, { recursive: true, mode: 0o700 });
      const copy = join(into, basename(real));
      copyFileSync(real, copy);
      return copy;
    });
    return { folder, files };
  } catch (error) {
    rmSync(folder, { recursive: true, force: true });
    if (error instanceof ResumeRefused) throw error;
    log.error('copying the files of an answer failed', undefined, { code: (error as NodeJS.ErrnoException).code });
    throw refusedFile();
  }
}

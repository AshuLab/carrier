import { existsSync } from 'node:fs';
import { readdir, readFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';

/**
 * The title Claude Code gave a conversation, read from its transcript: the one the person set with `/rename` (`custom-title`), else the one Claude wrote
 * itself from the first message (`ai-title`), the last of each. `undefined` while the file has none, is not there or cannot be read.
 *
 * The SDK's `getSessionInfo` reads the process's `CLAUDE_CONFIG_DIR`, and an account has its own (its `env`), so the file is looked for here: by the
 * conversation's id in every project folder of that account's config directory, since the folder's name is the CLI's to make.
 */
export async function readClaudeTitle(env: NodeJS.ProcessEnv, sessionId: string): Promise<string | undefined> {
  // an id comes from the CLI, but it names a file: only what an id is made of
  if (/^[\w-]+$/.test(sessionId) === false) return undefined;
  const projects = join(env.CLAUDE_CONFIG_DIR ?? join(homedir(), '.claude'), 'projects');
  try {
    for (const folder of await readdir(projects)) {
      const file = join(projects, folder, `${sessionId}.jsonl`);
      if (existsSync(file) === false) continue;
      let custom: string | undefined;
      let generated: string | undefined;
      for (const line of (await readFile(file, 'utf8')).split('\n')) {
        // most lines are messages: only those that can be a title are parsed
        if (line.includes('-title"') === false) continue;
        try {
          const entry = JSON.parse(line) as { type?: unknown; customTitle?: unknown; aiTitle?: unknown };
          if (entry.type === 'custom-title' && typeof entry.customTitle === 'string' && entry.customTitle.trim() !== '') custom = entry.customTitle;
          if (entry.type === 'ai-title' && typeof entry.aiTitle === 'string' && entry.aiTitle.trim() !== '') generated = entry.aiTitle;
        } catch {
          // a half-written last line: the next read has it
        }
      }
      return custom ?? generated;
    }
  } catch {
    // no projects folder yet: the conversation has not been written
  }
  return undefined;
}

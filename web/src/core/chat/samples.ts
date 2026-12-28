import type { Row, TurnSummary } from './feed/rows.ts';

/** What an agent did in a conversation that does not exist, to see how a real one will look. */
export function sampleWork(now: number): Row<'tools'> {
  const startedAt = now - 26_000;
  return {
    id: 'sample-tools', row: 'tools', thoughts: [], subagents: [], erred: false,
    calls: [
      { id: 'sample-read', tool: 'Read', kind: 'read', arg: 'src/upload/retry.ts', status: 'ok', startedAt, endedAt: startedAt + 400, output: ['export async function upload(file: File) {'] },
      { id: 'sample-run', tool: 'Bash', kind: 'shell', arg: 'pnpm test', status: 'ok', startedAt: startedAt + 1000, endedAt: startedAt + 4200, output: ['Tests  12 passed'] },
    ],
  };
}
export const sampleSummary: TurnSummary = { model: 'claude-sonnet-5-5', ms: 26_000, input: 18_400, cacheRead: 1_912_300, cacheWrite: 61_200, output: 2_104, context: 234_712 };

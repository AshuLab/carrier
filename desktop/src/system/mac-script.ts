import { spawn } from 'node:child_process';

const MOST_MS = 10_000;

/** Runs a script of this app with what macOS has for it, and gives what it says. `input` goes by the pipe: a command line is seen by every program. */
export const macScript = (script: string, input = '', most = MOST_MS): Promise<string | undefined> =>
  new Promise((resolve) => {
    const child = spawn('/usr/bin/osascript', ['-l', 'JavaScript', '-e', script], { stdio: ['pipe', 'pipe', 'ignore'], timeout: most });
    let said = '';
    child.stdout.setEncoding('utf8').on('data', (piece: string) => (said += piece));
    child.stdin.on('error', () => {}); // it ended before it read
    child.on('error', () => resolve(undefined));
    child.on('close', (code) => resolve(code === 0 ? said.trim() : undefined));
    child.stdin.end(input);
  });

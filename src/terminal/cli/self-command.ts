/**
 * The command that runs this same Carrier again with `args`, program first: for the detached engine, the server and the login job.
 * Under Node it is `node <script> …`; compiled with `bun compile` the executable is the whole program, and `process.argv[1]` is a path inside it (`/$bunfs/root/…`), not a file to hand to anything.
 */
export function selfCommand(args: string[]): string[] {
  const script = process.argv[1];
  if (script === undefined || script.startsWith('/$bunfs/')) return [process.execPath, ...args];
  return [process.execPath, ...process.execArgv, script, ...args];
}

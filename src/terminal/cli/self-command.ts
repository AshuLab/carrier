/**
 * The command that runs this same Carrier again with `args`, program first: for the detached engine, the server and the login job.
 * Under Node it is `node <script> …`; compiled with `bun compile` the executable is the whole program, and `process.argv[1]` is a path inside it (`/$bunfs/root/…`), not a file to hand to anything.
 */
export function selfCommand(args: string[]): string[] {
  if (isCompiled()) return [process.execPath, ...args];
  return [process.execPath, ...process.execArgv, process.argv[1]!, ...args];
}

/** Whether this Carrier is one executable made by `bun compile`, which runs with no Node. */
export const isCompiled = () => process.argv[1]?.startsWith('/$bunfs/') === true;

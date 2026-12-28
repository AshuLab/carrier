import type { MachineReplies, MachineRequest } from '../../../src/client/connection/protocol.ts';

type FieldsOf<Command extends MachineRequest['cmd']> = Omit<Extract<MachineRequest, { cmd: Command }>, 'cmd'>;

/** Asks something of the machine this client runs on, which no service does: start Fleet, share, look at the programs, keep the other hosts. Electron will be another one of these. */
export type AskMachine = <Command extends MachineRequest['cmd']>(cmd: Command, fields: FieldsOf<Command>) => Promise<MachineReplies[Command]>;

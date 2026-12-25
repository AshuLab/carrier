import { z } from 'zod';

// What a front-end that is not a Mac app asks of the machine it runs on, and that is of no session and no epic: `carrier web` answers it for its page.
// No service answers any of this, since another machine can reach a service.

export const hostIcons = ['carrier', 'desktop', 'server', 'home', 'cloud', 'chip', 'drive', 'terminal'] as const;

const address = z.string().max(300);
const name = z.string().max(300);
const token = z.string().max(500);
const icon = z.enum(hostIcons);
const hostId = z.uuid();
const device = z.string().min(1).max(300);

export const machineRequest = z.discriminatedUnion('cmd', [
  z.strictObject({ cmd: z.literal('startFleet') }),
  z.strictObject({ cmd: z.literal('programs') }),
  // letting other devices use this machine (`carrier server`)
  z.strictObject({ cmd: z.literal('sharing') }),
  z.strictObject({ cmd: z.literal('startSharing') }),
  z.strictObject({ cmd: z.literal('stopSharing') }),
  z.strictObject({ cmd: z.literal('sharingToken') }),
  z.strictObject({ cmd: z.literal('renewSharingToken') }),
  z.strictObject({ cmd: z.literal('blockDevice'), device }),
  z.strictObject({ cmd: z.literal('allowDevice'), device }),
  // the other machines this one uses
  z.strictObject({ cmd: z.literal('listHosts') }),
  z.strictObject({ cmd: z.literal('addHost'), address, name: name.optional(), token: token.optional(), icon: icon.optional() }),
  z.strictObject({ cmd: z.literal('editHost'), hostId, address: address.optional(), name: name.optional(), token: token.optional(), icon: icon.optional() }),
  z.strictObject({ cmd: z.literal('removeHost'), hostId }),
]);
export type MachineRequest = z.infer<typeof machineRequest>;

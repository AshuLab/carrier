import { z } from 'zod';

// What a front-end that is not a Mac app asks of the machine it runs on, and that is of no session and no epic: `carrier web` answers it for its page.
// No service answers any of this, since another machine can reach a service.

// `HostIcon` of the apps, in its order: a word is stored and never renamed
export const hostIcons = [
  'carrier', 'desktop', 'keyboard', 'server', 'stack', 'chip', 'drive', 'terminal', 'home', 'cloud', 'world', 'code', 'book', 'tool', 'package', 'cube', 'bolt', 'star', 'flag', 'sparkles', 'brain', 'robot', 'shield', 'branch',
] as const;

const path = z.string().max(4096).startsWith('/').refine((path) => path.includes('\0') === false);
const address = z.string().max(300);
const name = z.string().max(300);
const token = z.string().max(500);
const icon = z.enum(hostIcons);
const hostId = z.uuid();
const device = z.string().min(1).max(300);

/** How a dictation ended: its text stayed in the box, it was cancelled or it failed. */
export const dictationOutcomes = ['pasted', 'cancelled', 'failed'] as const;
/** The servers of language models that clean a dictation, both on this machine. */
export const cleanupServers = ['lmStudio', 'ollama'] as const;
const server = z.enum(cleanupServers);
const model = z.string().min(1).max(300);
const words = z.string().max(100_000);
const LONGEST_SOUND = 800_000;
const seconds = z.number().min(0).max(86_400);
export const dictation = z.strictObject({
  started: z.iso.datetime(),
  /** As it was heard, and after the cleanup when there was one. */
  text: words,
  cleaned: words.optional(),
  model,
  /** What was dictated, and what the recognizer and the cleanup took. */
  audio: seconds,
  transcription: seconds,
  cleanupModel: model.optional(),
  cleanupSeconds: seconds.optional(),
  outcome: z.enum(dictationOutcomes),
});

export const machineRequest = z.discriminatedUnion('cmd', [
  z.strictObject({ cmd: z.literal('startFleet') }),
  z.strictObject({ cmd: z.literal('programs') }),
  // where Carrier keeps its files
  z.strictObject({ cmd: z.literal('places') }),
  // in the file manager of this machine
  z.strictObject({ cmd: z.literal('showFile'), path }),
  // in the program this machine has for it, or only shown when it could run
  z.strictObject({ cmd: z.literal('openFile'), path }),
  // letting other devices use this machine (`carrier server`)
  z.strictObject({ cmd: z.literal('sharing') }),
  z.strictObject({ cmd: z.literal('startSharing') }),
  z.strictObject({ cmd: z.literal('stopSharing') }),
  // whether the login job of macOS keeps it running
  z.strictObject({ cmd: z.literal('keepSharing'), on: z.boolean() }),
  z.strictObject({ cmd: z.literal('sharingToken') }),
  z.strictObject({ cmd: z.literal('renewSharingToken') }),
  z.strictObject({ cmd: z.literal('blockDevice'), device }),
  z.strictObject({ cmd: z.literal('allowDevice'), device }),
  // the public picture of who a role signs as
  z.strictObject({ cmd: z.literal('githubPicture'), of: z.union([z.strictObject({ appId: z.string().regex(/^\d{1,12}$/) }), z.strictObject({ login: z.string().regex(/^[a-z\d][a-z\d-]{0,38}$/i) })]) }),
  // the other machines this one uses
  z.strictObject({ cmd: z.literal('listHosts') }),
  z.strictObject({ cmd: z.literal('addHost'), address, name: name.optional(), token: token.optional(), icon: icon.optional() }),
  z.strictObject({ cmd: z.literal('editHost'), hostId, address: address.optional(), name: name.optional(), token: token.optional(), icon: icon.optional(), /** Who the page heard answer there. */ serverId: z.guid().optional() }),
  z.strictObject({ cmd: z.literal('removeHost'), hostId }),
  // gives the server of `on` what it needs to use the host, with the token the page never has; `serverId` is who has to answer there
  z.strictObject({ cmd: z.literal('allowHost'), on: z.union([z.literal('local'), hostId]), hostId, serverId: z.guid() }),
  // what was dictated; `keep` is whether its text is, and it is counted either way
  z.strictObject({ cmd: z.literal('dictations') }),
  z.strictObject({ cmd: z.literal('recordDictation'), dictation, keep: z.boolean() }),
  z.strictObject({ cmd: z.literal('deleteDictation'), dictationId: z.uuid() }),
  z.strictObject({ cmd: z.literal('resetDictationStatistics') }),
  // the recording of a dictation that was kept, in pieces of 16-bit mono samples in base64, each after the one before; `from` is a byte
  z.strictObject({ cmd: z.literal('addDictationAudio'), dictationId: z.uuid(), sound: z.array(z.base64().max(LONGEST_SOUND)).min(1).max(10_000) }),
  z.strictObject({ cmd: z.literal('dictationAudio'), dictationId: z.uuid(), from: z.int().min(0).multipleOf(2) }),
  // the ones older than so many days, or all; the texts stay
  z.strictObject({ cmd: z.literal('deleteDictationAudio'), days: z.int().min(1).max(3650).optional() }),
  z.strictObject({ cmd: z.literal('cleanupModels'), server }),
  z.strictObject({ cmd: z.literal('cleanUp'), server, model, prompt: z.string().trim().min(1).max(20_000), text: words }),
]);
export type MachineRequest = z.infer<typeof machineRequest>;

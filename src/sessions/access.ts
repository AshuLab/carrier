import { lstatSync, realpathSync } from 'node:fs';
import { basename, dirname, isAbsolute, join, relative, sep } from 'node:path';
import type { ChatConversation, ChatEvent, ChatRunner } from './runner.ts';

// The access scale every chat has (ADR 0122), under one option, `permissionMode`: plan, default (asks), acceptEdits, auto, free.
// An adapter offers the steps its agent has. `free` is given here to every agent whose adapter has none of its own: Carrier answers its requests.

export const ACCESS = 'permissionMode';
export const FREE = 'free';

/** What a person decides whatever the access: a plan to approve, questions to answer. */
const PERSONS = new Set(['ExitPlanMode', 'AskUserQuestion']);

/** Options as they are now: Codex had two of its own about access before the scale, which sessions, defaults and plans may still hold. */
export function currentOptions(options: Record<string, string>): Record<string, string> {
  const { approvalPolicy, sandbox, ...rest } = options;
  if (approvalPolicy === undefined && sandbox === undefined) return options;
  return { [ACCESS]: sandbox === 'read-only' ? 'plan' : approvalPolicy === 'on-request' || approvalPolicy === 'never' ? 'auto' : 'default', ...rest };
}

/** The access a session keeps when another agent takes it over: a step every agent has, never a freer one. */
export const keptAccess = (options: Record<string, string>) => {
  const now = currentOptions(options)[ACCESS];
  return { [ACCESS]: now === FREE || now === 'acceptEdits' ? now : 'default' };
};

/** Runs an agent with `free` among its steps. */
export function withFree(runner: ChatRunner): ChatRunner {
  return {
    async open({ options: { ...options } = {}, ...args }) {
      const wanted = options[ACCESS] === FREE;
      let inner: ChatConversation;
      if (wanted === false) inner = await runner.open({ ...args, options });
      else {
        delete options[ACCESS];
        inner = await runner.open({ ...args, options });
        const steps = inner.options.find((option) => option.id === ACCESS);
        const base = steps?.values.some((value) => value.id === FREE) ? FREE : 'default';
        if (steps !== undefined && steps.current !== base && steps.values.some((value) => value.id === base)) {
          await inner.setOption(ACCESS, base).catch(async (error) => {
            await inner.close();
            throw error;
          });
        }
      }
      return freed(inner, wanted);
    },
  };
}

function freed(inner: ChatConversation, free: boolean): ChatConversation {
  const steps = () => inner.options.find((option) => option.id === ACCESS);
  if (steps()?.values.some((value) => value.id === FREE)) return inner;
  /** The agent asks in this step, so Carrier can answer; in another (its plan) the agent has put itself there and the step is what it says. */
  const asking = () => (steps()?.current ?? 'default') === 'default';
  const listeners: ((event: ChatEvent) => void)[] = [];
  const answered = new Set<string>();
  const emit = (event: ChatEvent) => listeners.forEach((listener) => listener(event));
  inner.onEvent((event) => {
    if (event.kind === 'approval' && free && asking() && event.questions === undefined && !PERSONS.has(event.tool)) {
      const once = event.choices.find((choice) => choice.allow && !choice.lasts);
      if (once !== undefined) {
        answered.add(event.approvalId);
        return inner.answer(event.approvalId, once.id);
      }
    }
    if (event.kind === 'approval_answered' && answered.delete(event.approvalId)) return;
    emit(event.kind === 'option' && event.id === ACCESS && event.value === 'default' && free ? { ...event, value: FREE } : event);
  });
  const own: Partial<ChatConversation> = {
    get options() {
      const found = steps();
      const step = { id: FREE, label: 'Free' };
      if (found === undefined) return [{ id: ACCESS, label: 'Permission mode', values: [{ id: 'default', label: 'Ask', detail: 'What this agent asks reaches you; its own settings say when it asks.' }, step], current: free ? FREE : 'default' }, ...inner.options];
      return inner.options.map((option) => (option.id === ACCESS ? { ...option, values: [...option.values, step], current: free && asking() ? FREE : option.current } : option));
    },
    async setOption(id, value) {
      if (id !== ACCESS) return inner.setOption(id, value);
      const was = free;
      free = value === FREE;
      const to = free ? 'default' : value;
      try {
        if (steps() !== undefined && steps()!.current !== to) await inner.setOption(ACCESS, to);
        else if (was !== free) emit({ kind: 'option', id: ACCESS, value });
      } catch (error) {
        free = was;
        throw error;
      }
    },
    onEvent: (listener) => void listeners.push(listener),
  };
  return new Proxy(inner, {
    get(target, key) {
      if (key in own) return Reflect.get(own, key);
      const value = Reflect.get(target, key, target);
      return typeof value === 'function' ? value.bind(target) : value;
    },
  });
}

/** Whether a change of these files stays in the folder. A path that cannot be told, one through a link that leaves it, and one with a hidden part (Git's hooks, an agent's own settings: a hook is a command) do not. */
export function staysInside(folder: string, paths: unknown[]): boolean {
  const root = realOf(folder);
  return root !== undefined && paths.length > 0 && paths.every((path) => {
    if (typeof path !== 'string' || path.trim() === '' || path.includes('\0') || path.startsWith('~') || path.split(/[\\/]/).includes('..')) return false;
    const real = realOf(isAbsolute(path) ? path : join(root, path));
    const from = real === undefined ? '..' : relative(root, real);
    return from !== '' && !isAbsolute(from) && !from.split(sep).some((part) => part.startsWith('.'));
  });
}

/** The path with its links followed; a file that is not there yet is in its folder's real path. */
function realOf(path: string): string | undefined {
  try {
    return realpathSync.native(path);
  } catch (error) {
    if ((error as NodeJS.ErrnoException).code !== 'ENOENT' || dirname(path) === path) return undefined;
  }
  try {
    lstatSync(path);
    return undefined; // a link to nowhere
  } catch {}
  const parent = realOf(dirname(path));
  return parent === undefined ? undefined : join(parent, basename(path));
}

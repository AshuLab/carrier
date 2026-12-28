// An agent's message that is one JSON object, as a report instead of its braces: the rules of the Mac app (`JSONMessage.swift`).

export type Check = { name: string; passed: boolean };
export type FieldValue = { is: 'flag'; on: boolean } | { is: 'number' | 'text' | 'code'; text: string } | { is: 'link'; text: string; url: string } | { is: 'list'; items: string[] } | { is: 'checks'; checks: Check[] };
/** What `ship` says of a slice that is done. */
export type SliceReport = { is: 'slice'; slice?: string | number; outcome: string; tone: 'good' | 'warning' | 'stop'; pull?: { url: string; number?: string }; branch?: string; checks: Check[]; note?: string };
export type JsonMessage = SliceReport | { is: 'fields'; fields: { label: string; value: FieldValue }[] };

const sliceKeys = ['slice', 'outcome', 'branch', 'pr', 'definitionOfDone', 'note'];
const isObject = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && Array.isArray(value) === false;
const textOf = (value: unknown) => (typeof value === 'string' ? value : undefined);

function webAddress(text: string): URL | undefined {
  const url = /^https?:\/\/\S+$/.test(text) ? URL.parse(text) : null;
  return url ?? undefined;
}
/** "definitionOfDone" and "pr_url" as "Definition of done" and "Pr url". */
export function sentence(key: string): string {
  const words = key.replace(/([a-z\d])([A-Z])/g, '$1 $2').replace(/[-_]/g, ' ').toLowerCase();
  return words.slice(0, 1).toUpperCase() + words.slice(1);
}
/** The ones not done first. */
function checksOf(value: unknown): Check[] | undefined {
  if (isObject(value) === false) return undefined;
  const all = Object.entries(value);
  if (all.length === 0 || all.some(([, passed]) => typeof passed !== 'boolean')) return undefined;
  return all.map(([name, passed]) => ({ name, passed: passed === true })).toSorted((a, b) => Number(a.passed) - Number(b.passed));
}
function fieldOf(value: unknown): FieldValue | undefined {
  if (value === null) return undefined;
  if (typeof value === 'boolean') return { is: 'flag', on: value };
  if (typeof value === 'number') return { is: 'number', text: String(value) };
  if (typeof value === 'string') {
    const url = webAddress(value);
    if (url) return { is: 'link', url: url.href, text: url.host === 'github.com' ? url.pathname.slice(1) : value };
    return { is: /^\S*[/#]\S*$/.test(value) ? 'code' : 'text', text: value };
  }
  if (Array.isArray(value) && value.every((one) => typeof one === 'string' || typeof one === 'number')) return { is: 'list', items: value.map(String) };
  const checks = checksOf(value);
  return checks ? { is: 'checks', checks } : { is: 'code', text: JSON.stringify(value) };
}

/** The message as an object, bare or in a fence; undefined for anything else, which stays text. A slice report with one more key is shown whole, as fields. */
export function jsonMessage(text: string): JsonMessage | undefined {
  const body = /^```[^\n]*\n([^]*)\n```$/.exec(text.trim())?.[1]?.trim() ?? text.trim();
  if (body.startsWith('{') === false) return undefined;
  let object: unknown;
  try {
    object = JSON.parse(body);
  } catch {
    return undefined;
  }
  if (isObject(object) === false || Object.keys(object).length === 0) return undefined;
  const { slice, outcome, branch, pr, definitionOfDone, note } = object;
  const checks = checksOf(definitionOfDone);
  if (typeof outcome === 'string' && checks && Object.keys(object).every((key) => sliceKeys.includes(key))) {
    const url = webAddress(textOf(pr) ?? '');
    return {
      is: 'slice', slice: typeof slice === 'number' ? slice : textOf(slice), outcome: sentence(outcome), tone: outcome.includes('ready') ? 'good' : outcome.includes('human') ? 'stop' : 'warning',
      ...(url && { pull: { url: url.href, number: /\/pull\/(\d+)$/.exec(url.pathname)?.[1] } }), branch: textOf(branch), checks, note: textOf(note),
    };
  }
  return { is: 'fields', fields: Object.entries(object).flatMap(([key, value]) => {
    const field = fieldOf(value);
    return field === undefined ? [] : [{ label: sentence(key), value: field }];
  }) };
}

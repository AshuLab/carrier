import { homedir } from 'node:os';
import type { Detected } from '../../doctor/detect.ts';
import { harnessLabel, harnessNames, type HarnessName } from '../../harnesses/names.ts';
import { localKinds, localLabel, type LocalProvider } from '../../harnesses/local.ts';
import { sameAccount } from '../../config/resolve.ts';
import type { AIProvider, Extra, Failover, Identity, Role } from './build-config.ts';

const skillStages = ['ship', 'fix', 'review', 'publish'] as const;

/** `~` for the home folder, for what is shown to a person. */
export const tilde = (path: string) => (path.startsWith(`${homedir()}/`) ? `~${path.slice(homedir().length)}` : path);

/** What an AI provider runs: the CLI, where a local one is served and the config folder when it has one. */
export const providerLine = (p: AIProvider) => [harnessLabel[p.harness], ...(p.provider ? [`${localLabel[p.provider]} (local)`] : []), ...(p.configDir ? [tilde(p.configDir)] : [])].join(' · ');

const personaLine = ({ persona }: Role) => (persona ? [`${persona.name ?? '(no name)'}${persona.prompt ? ` · ${persona.prompt.length > 60 ? `${persona.prompt.slice(0, 59)}…` : persona.prompt}` : ''}`] : []);
const roleLine = (r: Role, providers: Record<string, AIProvider>) => {
  const p = providers[r.provider];
  const pDesc = p ? `${r.provider} (${providerLine(p)})` : r.provider;
  return [`${r.identity.kind === 'gh' ? 'your gh login' : r.identity.agent} · ${pDesc} · ${r.model}${r.effort ? ` · ${r.effort}` : ''}`, ...personaLine(r).map((item) => `\n              persona: ${item}`)].join('');
};

const identityLine = (identity: Identity) => (identity.kind === 'gh' ? 'your gh login' : identity.agent);

const loginText = { in: 'signed in', out: 'signed out', unknown: 'login not checked' } as const;

/** What the detector found, one line per tool: where the binary is and its version, whether it is signed in, which servers answer. */
export const foundLines = ({ harnesses, accounts, servers }: Detected) => [
  ...harnessNames.map((harness) => {
    const found = harnesses[harness];
    if (!found.found) return `${harnessLabel[harness].padEnd(12)} not found`;
    return `${harnessLabel[harness].padEnd(12)} ${[tilde(found.path), found.version, accounts[harness] === undefined ? undefined : loginText[accounts[harness]]].filter((part) => part !== undefined).join(' · ')}`;
  }),
  ...localKinds.map((kind) => `${localLabel[kind].padEnd(12)} ${servers[kind].running ? `running · ${servers[kind].models.length} models` : 'not running'}`),
];

/** The steps of a failover chain as one line: `claude opus → codex`. */
export const stepsLine = (steps: { provider: string; model?: string }[]) => steps.map((step) => (step.model ? `${step.provider} ${step.model}` : step.provider)).join(' → ');

/** A failover chain per role, as one line: `author: claude opus → codex`. */
export const failoverLine = (failover: Failover) =>
  Object.entries(failover.roles ?? {})
    .filter(([_, steps]) => steps.length > 0)
    .map(([role, steps]) => `${role}: ${stepsLine(steps)}`)
    .join(' · ');

/** The skills the roles name, one line per role that names any (`author: ship my-ship, fix my-fix`); none when no role names one, so the recap says nothing about skills then. */
const skillLines = (roles: [string, Role | undefined][]) =>
  roles.flatMap(([who, role]) => {
    const stages = skillStages.filter((stage) => role?.skills?.[stage] !== undefined).map((stage) => `${stage} ${role!.skills![stage] ?? 'none'}`);
    return stages.length > 0 ? [`${who}: ${stages.join(', ')}`] : [];
  });

/** What is about to be written, in one box. */
export const summary = (
  repos: string[],
  author: Role,
  reviewer: Role,
  providers: Record<string, AIProvider>,
  failover: Failover | undefined,
  out: string,
  providersPath: string,
  leadReviewer?: Role,
  orchestrator?: Identity,
  extraReviewers: Extra[] = [],
) => {
  const skills = skillLines([['author', author], ['reviewer', reviewer], ...extraReviewers.map((extra): [string, Role] => [extra.name, extra.role]), ['lead reviewer', leadReviewer]]);
  return [
    ['Repos', repos.length > 0 ? repos.join(', ') : 'none yet'],
    ...(sameAccount(author.identity, reviewer.identity) ? [['Profile', 'shared: author and reviewer act as the same GitHub account, and the signature in what they publish will show it']] : []),
    ['Orchestrator', identityLine(orchestrator ?? author.identity)],
    ['Accounts', Object.keys(providers).join(', ')],
    ['Author', roleLine(author, providers)],
    ['Reviewer', roleLine(reviewer, providers)],
    // An extra that declares no failover uses the Reviewer's, so its line says so when the Reviewer has any.
    ...extraReviewers.map(({ name, type, role, failover: steps }) => {
      const reviewerSteps = (failover?.roles?.reviewer ?? []).length > 0;
      const own = steps && steps.length > 0 ? stepsLine(steps) : reviewerSteps ? "the Reviewer's" : undefined;
      return ['Extra', `${name} · ${type} · ${roleLine(role, providers)}${own ? `\n              failover: ${own}` : ''}`];
    }),
    ...(leadReviewer ? [['Lead reviewer', roleLine(leadReviewer, providers)]] : []),
    ...(failover?.roles && failoverLine(failover) !== '' ? [['Failover', failoverLine(failover)]] : []),
    ...(skills.length > 0 ? [['Skills', skills.join('\n              ')]] : []),
    ['Config', tilde(out)],
    ['Accounts file', `${tilde(providersPath)} (the Carrier folder, wherever the config goes)`],
  ]
    .map(([label, value]) => `${label!.padEnd(14)}${value}`)
    .join('\n');
};

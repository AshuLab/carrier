import type { DraftReference, NewSessionDraftPlan, PlanRequest, Reference } from '../../../../src/client/connection/protocol.ts';

// A plan (what is sent to open a session) and a draft (what is kept while it is not sent) say the same in two shapes.

export const draftOf = ({ workspace, worktree, branch, agent, options }: PlanRequest): NewSessionDraftPlan => ({
  workspaceKind: workspace.kind === 'project' ? 'newProject' : workspace.kind,
  ...(workspace.kind === 'folder' && { folder: workspace.folder }),
  ...(workspace.kind === 'repo' && { repo: workspace.repo }),
  ...(workspace.kind === 'project' && { newProject: workspace.name }),
  worktree: worktree !== undefined,
  worktreeName: worktree?.name,
  startFrom: worktree?.startFrom,
  branch,
  agent,
  options,
});

export const draftReference = (reference: Reference): DraftReference =>
  reference.kind === 'session' ? { kind: 'session', sessionId: reference.sessionId, label: reference.token } : { kind: 'agent', agent: reference.agent, label: reference.token };

export const referenceOf = ({ kind, sessionId, agent, label: token }: DraftReference): Reference[] => {
  if (kind === 'session') return sessionId ? [{ kind, token, sessionId }] : [];
  return agent ? [{ kind, token, agent }] : [];
};

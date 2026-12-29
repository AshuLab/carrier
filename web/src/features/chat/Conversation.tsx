import { FolderIcon } from '@/components/icons';
import { useMemo, useState, useSyncExternalStore } from 'react';
import { Capsule } from '@/components/Capsule';
import { WithPanel } from '@/components/WithPanel';
import { Button } from '@/components/ui/button';
import { toast } from '@/components/ui/toast';
import { backgroundWork } from '../../core/chat/background.ts';
import type { OpenConversation } from '../../core/chat/conversations.ts';
import { withEnded } from '../../core/chat/ended-work.ts';
import { contextUse } from '../../core/chat/feed/around.ts';
import { feedRows } from '../../core/chat/feed/feed.ts';
import { subagentWork } from '../../core/chat/feed/launched.ts';
import { preparations } from '../../core/chat/feed/preparations.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { pageFile } from '../../core/chat/pages.ts';
import { agentMatches, cutQuote, quoteOf, referencesIn, tokenFor } from '../../../../src/client/message/composing.ts';
import { accountOfAgent } from '../../core/host/accounts.ts';
import { activityOf } from '../../../../src/client/sessions/activity.ts';
import { CallHeader } from '../call/CallHeader.tsx';
import { FilesPanel } from '../files/FilesPanel.tsx';
import { SentMessage } from '../message/SentMessage.tsx';
import { ProjectIcon } from '../projects/ProjectIcon.tsx';
import { sentAs } from '../../core/message/sent.ts';
import { titleOf } from '../sessions/session-words.ts';
import { BackButton } from '../shell/HistoryButtons.tsx';
import { PageHeader } from '../shell/PageHeader.tsx';
import { BackgroundMenus } from './BackgroundMenus.tsx';
import type { ConversationProps } from './ConversationPage.tsx';
import { Dock } from './Dock.tsx';
import { Feed, type FeedProps } from './Feed.tsx';
import type { ItemActions } from './FeedItem.tsx';
import { PreparationCard } from './PreparationCard.tsx';
import { SubagentView, subagentTitle } from './SubagentView.tsx';
import { SelectionPill } from './SelectionPill.tsx';
import { PersonMessage } from './PersonMessage.tsx';

const locale = navigator.language;

/** What a session said and did, where the next message is written, and its files at the right. */
export function Conversation(props: ConversationProps & OpenConversation) {
  const { host, where, preferences, row, openSession: { sessionId, message }, openHere, open, elsewhere, there, askApart, conversation, box, ended, files, links } = props;
  const state = useSyncExternalStore(conversation.subscribe, conversation.state);
  const written = useSyncExternalStore(box.subscribe, box.state);
  const chosen = useSyncExternalStore(preferences.subscribe, preferences.state);
  const explorer = useSyncExternalStore(files.subscribe, files.state);
  const { sessions, calls } = useSyncExternalStore(host.sessions.subscribe, host.sessions.state);
  const { cleared, events: before } = useSyncExternalStore(ended.subscribe, ended.state);
  const { offers } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const [isFull, setFull] = useState(false);
  const [opened, setOpened] = useState<string[]>([]); // a subagent, and the ones opened from it
  const subagent = opened.at(-1);
  const openSubagent = useMemo(() => (callId: string) => {
    setOpened((all) => [...all, callId]);
    const start = ended.state().events.find((event) => event.kind === 'task' && event.callId === callId);
    if (start) void conversation.loadBefore(start.id);
  }, [ended, conversation]);
  const { session, events, streaming, approvals, hasOlder } = state;
  const activity = activityOf(session);
  const isBusy = activity !== 'idle';

  const rows = useMemo(() => feedRows(events, { streaming, waiting: approvals.map(({ approvalId }) => approvalId), working: isBusy }), [events, streaming, approvals, isBusy]);
  const steps = useMemo(() => preparations(events, { preparation: session?.preparation ?? null, complete: hasOlder === false }), [events, session?.preparation, hasOlder]);
  const all = useMemo(() => withEnded(before, events), [before, events]);
  const looked = useMemo(() => (subagent === undefined ? undefined : subagentWork(all, subagent, isBusy)), [all, subagent, isBusy]);
  const scope = looked?.subagent.taskId;
  const background = session?.background;
  const work = useMemo(() => backgroundWork({ sessionId, events: all, working: isBusy, background: background ?? [], sessions, cleared, scope, there }), [sessionId, all, isBusy, background, sessions, cleared, scope, there]);

  const canWrite = box.takesMessages() && state.gone === false;
  const folder = openHere && session?.folder;
  const carrierFolder = useSyncExternalStore(host.catalog.subscribe, host.catalog.state).info?.carrierFolder;
  const run = useMemo(() => (action: Promise<unknown>) => void action.catch((error: Error) => toast.add({ type: 'error', title: copy.chatProblemFailed(locale), description: error.message })), []);
  const said = useMemo(() => events.findLast((event): event is Extract<typeof event, { kind: 'user' }> => event.kind === 'user' && event.from === undefined), [events]);
  const actions = useMemo<ItemActions>(() => ({
    sessionId,
    host: host.connection,
    agent: session?.agent,
    isBusy,
    files: { links, files, folder, openHere: (action) => openHere && run(openHere(action)) },
    openSession: open,
    elsewhere,
    titleThere: (serverId, id) => {
      const other = there(serverId, id);
      return other && titleOf(other);
    },
    openPage: openHere && carrierFolder !== undefined ? (page) => run(openHere({ do: 'open', path: pageFile(carrierFolder, sessionId, page) })) : undefined,
    commands: box.commands(),
    accountOf: (name) => accountOfAgent(offers, name),
    titleOf: (id) => {
      const other = host.sessions.find(id);
      return other && titleOf(other);
    },
    ...(canWrite && {
      quote: (words: string) => {
        box.setQuote(quoteOf(words));
        document.getElementById('message')?.focus();
      },
      send: (words: string) => run(conversation.send(words)),
      ...(said && { retry: () => run(conversation.send(sentAs(said))) }),
    }),
    fork: (eventId) => run(conversation.fork(eventId).then(({ session: made }) => open(made.id))),
  }), [host, sessionId, session?.agent, isBusy, links, files, folder, carrierFolder, openHere, open, elsewhere, there, canWrite, box, conversation, run, said, offers, state.commands]);

  const reply = (words: string, agent?: string) => {
    box.setQuote(cutQuote(words));
    document.getElementById('message')?.focus();
    if (agent === undefined) return;
    const { text, references } = box.state();
    const token = tokenFor(agent, agent, references); // named first, so that what is written after it is for that agent
    box.pick({ kind: 'agent', agent, token });
    if (referencesIn(text, [{ kind: 'agent', agent, token }]).length === 0) box.setText(`${token} ${text}`);
  };
  const isFirst = events.every(({ kind }) => kind !== 'user');
  const cards = (after: string | undefined) => steps.filter((one) => one.after === after).map((one) => <PreparationCard key={one.id} preparation={one} />);
  const feed: Omit<FeedProps, 'rows'> = {
    events, chosen, actions,
    older: hasOlder ? { reading: state.readingOlder, load: () => void conversation.loadOlder() } : undefined,
    before: <>{message && isFirst && <PersonMessage><SentMessage host={host.connection} message={message} /></PersonMessage>}{cards(undefined)}</>,
    under: Object.fromEntries(steps.flatMap(({ after }) => (after === undefined ? [] : [[after, cards(after)]]))),
    after: written.sending && (message !== written.sending || isFirst === false) && <PersonMessage isSending><SentMessage host={host.connection} message={written.sending} /></PersonMessage>,
  };
  const stopTasks = (tasks: string[]) => run(Promise.all(tasks.map((taskId) => conversation.stopTask(taskId))));
  const worktree = session?.workspace.kind === 'worktree' ? session.folder.split('/').at(-1) : undefined;
  const of = row && {
    icon: <ProjectIcon host={host} project={row.listed} path={row.base} name={row.project} scratch={row.session.scratch} className="size-5 rounded-[5px] after:rounded-[5px] **:data-[slot=avatar-fallback]:rounded-[5px] **:data-[slot=avatar-fallback]:text-[0.5625rem] **:data-[slot=avatar-image]:rounded-[5px] [&_svg]:size-3!" />,
    name: row.session.scratch ? copy.sessionScratch(locale) : row.project,
  };
  const menus = <BackgroundMenus work={work} clear={(ids) => run(ended.clear(ids))} open={open} elsewhere={elsewhere} openSubagent={openSubagent} looked={looked?.subagent} stop={stopTasks} />;
  const title = titleOf(session ?? { title: null });
  const filesWords = explorer.isOpen ? copy.explorerHide(locale) : copy.explorerShow(locale);
  const filesButton = session?.call ? null : <Capsule><Button variant={explorer.isOpen ? 'secondary' : 'ghost'} size="icon-sm" aria-pressed={explorer.isOpen} aria-label={filesWords} title={filesWords} onClick={() => files.setOpen(explorer.isOpen === false)}><FolderIcon /></Button></Capsule>;
  const header = looked ? (
    <PageHeader where={where} title={subagentTitle(looked.subagent)} subtitle={`${looked.subagent.type ?? copy.chatSubagentTypeDefault(locale)} · ${copy.chatSubagentOf(locale, { session: title })}`} leading={<BackButton words={copy.epicsToolbarBackToConversation(locale)} back={() => setOpened(opened.slice(0, -1))} />}>{menus}{filesButton}</PageHeader>
  ) : session?.call ? <CallHeader where={where} sessionId={sessionId} calls={calls} open={open}>{menus}</CallHeader> : <PageHeader where={where} title={title} of={of} subtitle={worktree}>{menus}{filesButton}</PageHeader>;
  return (
    <WithPanel label={copy.explorerResize(navigator.language)} size={420} header={header} isFull={isFull} panel={explorer.isOpen && <FilesPanel explorer={files} preferences={preferences} isFull={isFull} setFull={setFull} openHere={folder ? (how, path) => run(openHere!({ do: how, path: [folder, path].filter(Boolean).join('/') })) : undefined} mention={canWrite ? (name) => box.setText(`${box.state().text}${box.state().text === '' ? '' : ' '}${name} `) : undefined} />}>
      {looked ? <SubagentView key={subagent} work={looked} back={() => setOpened([])} feed={{ events, chosen, actions: { ...actions, isBusy: looked.subagent.status === 'running', quote: undefined, fork: undefined, send: undefined } }} /> : (
        <>
          <Feed key="feed" rows={rows} {...feed} />
          <SelectionPill reply={canWrite ? reply : undefined} agents={agentMatches(offers?.agents ?? [], '').map(({ name }) => name).filter((name) => name !== session?.agent)} askApart={askApart} />
          <Dock {...props} context={contextUse(rows)} run={run} />
        </>
      )}
    </WithPanel>
  );
}

import { useEffect, useState } from 'react';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import type { MachineReplies } from '../../../connection/protocol.ts';
import * as copy from '../../../core/copy/copy.generated.ts';
import type { SettingsProps } from '../settings-props.ts';

const locale = navigator.language;
const words = {
  folder: [copy.engineFolderTitle(locale), copy.engineFolderDetail(locale)], logs: [copy.engineLogsTitle(locale), copy.engineLogsDetail(locale)], startLog: [copy.engineStartLogTitle(locale), copy.engineStartLogDetail(locale)],
} as const;

/** Where Carrier keeps its files on this machine, to look at them. */
export function FleetFiles({ ask }: Pick<SettingsProps, 'ask'>) {
  const [places, setPlaces] = useState<MachineReplies['places']>();
  const [problem, setProblem] = useState<{ name: string; message: string }>();
  useEffect(() => void ask('places', {}).then(setPlaces, () => {}), [ask]); // with no answer there is nothing to show
  if (places === undefined) return null;
  const go = (name: keyof typeof words) => void ask(name === 'startLog' ? 'openFile' : 'showFile', { path: places[name].path }).then(() => setProblem(undefined), (error: Error) => setProblem({ name, message: error.message }));
  return (
    <RowGroup title={copy.engineGroupFiles(locale)}>
      {(Object.keys(words) as (keyof typeof words)[]).map((name) => (
        <Row key={name} title={words[name][0]} detail={<>{words[name][1]}<br /><span className="font-mono">{places[name].path}</span></>} problem={problem?.name === name ? problem.message : undefined}>
          <Button size="sm" variant="outline" disabled={places[name].exists === false} onClick={() => go(name)}>{copy.engineFileButton(locale, { which: places[name].exists === false ? 'missing' : name === 'startLog' ? 'open' : 'reveal' })}</Button>
        </Row>
      ))}
    </RowGroup>
  );
}

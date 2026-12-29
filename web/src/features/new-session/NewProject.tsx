import { useState, useSyncExternalStore, type FormEvent } from 'react';
import { Button } from '@/components/ui/button';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import type { Host } from '../../core/app/hosts.ts';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { projectNameProblem } from '../../core/new-session/place-options.ts';
import { FolderBrowser } from './FolderBrowser.tsx';
import { Destination } from './PickList.tsx';

const locale = navigator.language;
type Props = { host: Pick<Host, 'connection' | 'catalog'>; /** Only one made at once can go elsewhere: `parent` is where. */ makesNow?: boolean; pick(name: string, parent?: string): void };

/** An empty folder with git ready. */
export function NewProject({ host, makesNow = false, pick }: Props) {
  const { info } = useSyncExternalStore(host.catalog.subscribe, host.catalog.state);
  const [name, setName] = useState('');
  const [problem, setProblem] = useState('');
  const [parent, setParent] = useState<string>();
  const [isChoosing, setChoosing] = useState(false);
  if (isChoosing) return <FolderBrowser host={host} from={parent ?? info?.projectsFolder} pick={(folder) => {
    setParent(folder);
    setChoosing(false);
  }} />;
  const into = parent ?? info?.projectsFolder;
  const make = async () => {
    const why = await projectNameProblem(host.connection, into!, name);
    setProblem(why === undefined ? '' : why === 'invalid' ? copy.projectsNewNameHint(locale) : copy.projectsNewNameTaken(locale, { name }));
    if (why === undefined) pick(name, parent);
  };
  const submit = (event: FormEvent) => {
    event.preventDefault();
    make().catch((error: Error) => setProblem(error.message));
  };
  return (
    <form className="flex min-h-80 flex-col gap-3" onSubmit={submit}>
      <p className="text-sm text-muted-foreground">{makesNow ? copy.projectsNewDetailSettings(locale) : copy.projectsNewDetailNewSession(locale)}</p>
      <Field data-invalid={problem !== ''}>
        <FieldLabel htmlFor="project-name">{copy.projectsNewNameLabel(locale)}</FieldLabel>
        <Input id="project-name" autoFocus value={name} aria-invalid={problem !== ''} onChange={({ target }) => {
          setName(target.value);
          setProblem('');
        }} />
        {problem ? <FieldError>{problem}</FieldError> : <FieldDescription>{copy.projectsNewNameHint(locale)}</FieldDescription>}
      </Field>
      <Destination label={copy.projectsNewChooseWhere(locale)} change={makesNow ? () => setChoosing(true) : undefined}>{copy.projectsNewWillCreateIn(locale)} <span className="font-mono">{into ?? '~'}/local/{name || '…'}</span></Destination>
      <Button type="submit" className="self-start" disabled={into === undefined || name === ''}>{copy.projectsNewTitle(locale)}</Button>
    </form>
  );
}

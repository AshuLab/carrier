import { useState } from 'react';
import { SparklesIcon } from '@/components/icons';
import { ChoiceSelect } from '@/components/ChoiceSelect';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import type { SessionsReplies } from '../../../../../src/client/connection/protocol.ts';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { useProblem } from '../fleet/FleetSettings.tsx';
import type { SettingsProps } from '../settings-props.ts';
import { serverIcons, serverNames, serverWords } from './ServerScreen.tsx';

const locale = navigator.language;

/** The local model that titles the sessions. */
export function SessionTitles({ settings, value: { servers, textGenerator: used } }: Pick<SettingsProps, 'settings'> & { value: SessionsReplies['providers'] }) {
  const problem = useProblem(settings);
  const [said, setSaid] = useState<string>();
  const choose = (choice: { server: keyof typeof serverNames; model: string } | null) => void settings.change('generator', 'setTextGenerator', { choice });
  const retitle = async () => {
    const done = await settings.regenerateTitles();
    if (done) setSaid(done.started === 0 ? copy.providersRetitleNothing(locale) : copy.providersRetitleStarted(locale, { count: done.started }));
  };
  return (
    <RowGroup title={copy.providersGroupGenerators(locale)} note={copy.providersGeneratorsFooter(locale)}>
      <Row title={copy.providersInUse(locale)} detail={used ? copy.providersGeneratorInUse(locale, { model: used.model, server: serverNames[used.kind] }) : copy.providersNoneChosen(locale)} problem={problem('generator')}>
        {used && <Button size="sm" variant="secondary" title={copy.providersClearHelp(locale)} onClick={() => choose(null)}>{copy.providersClear(locale)}</Button>}
      </Row>
      {servers.map((server) => {
        const mine = used?.kind === server.kind ? used.model : '';
        const isReady = server.running && server.models.length > 0;
        const label = copy.providersModelOf(locale, { server: serverNames[server.kind] });
        return (
          <Row key={server.kind} icon={serverIcons[server.kind]} title={serverNames[server.kind]} detail={isReady ? mine === '' && copy.providersChooseModel(locale) : serverWords(server)}>
            {isReady && <ChoiceSelect label={label} value={mine} choices={[{ value: '', words: copy.providersNotUsedChoice(locale) }, ...server.models.map((model) => ({ value: model, words: model }))]} choose={(model) => (model === '' ? mine !== '' && choose(null) : choose({ server: server.kind, model }))} />}
          </Row>
        );
      })}
      {used && <Row title={copy.providersTitlesTitle(locale)} detail={said ?? copy.providersTitlesDetail(locale)} problem={problem('titles')}><Button size="sm" variant="secondary" title={copy.providersWriteTitlesHelp(locale)} onClick={() => void retitle()}><SparklesIcon />{copy.providersWriteTitles(locale)}</Button></Row>}
    </RowGroup>
  );
}

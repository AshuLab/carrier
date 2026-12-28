import { cn } from 'cn';
import { ArrowRightIcon } from '@/components/icons';
import { Row, RowGroup } from '@/components/Rows';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

const locale = navigator.language;
const Box = ({ title, detail, isOptional }: { title: string; detail: string; isOptional?: boolean }) => (
  <div className={cn('flex-1 rounded-lg border px-3 py-2.5', isOptional ? 'border-dashed' : 'bg-muted/60')}><p className="font-medium">{title}</p><p className="text-muted-foreground">{detail}</p></div>
);
const Arrow = () => <ArrowRightIcon aria-hidden className="size-4 shrink-0 text-muted-foreground max-sm:rotate-90 max-sm:self-center" />;

/** The app, the servers it talks to and the agents on each. */
export const HowItFits = () => (
  <RowGroup>
    <div className="flex items-stretch gap-2 p-4 text-xs max-sm:flex-col sm:items-center">
      <Box title={copy.onboardingDiagramAppTitle(locale)} detail={copy.onboardingDiagramAppDetail(locale)} />
      <Arrow />
      <div className="flex flex-[1.6] flex-col gap-2">
        <Box title={copy.onboardingDiagramServerTitle(locale)} detail={copy.onboardingDiagramServerDetail(locale)} />
        <Box title={copy.onboardingDiagramRemoteTitle(locale)} detail={copy.onboardingDiagramRemoteDetail(locale)} isOptional />
      </div>
      <Arrow />
      <Box title={copy.onboardingDiagramAgentsTitle(locale)} detail={copy.onboardingDiagramAgentsDetail(locale)} />
    </div>
    <Row title={copy.onboardingOutlivesTitle(locale)} detail={copy.onboardingOutlivesDetail(locale)} />
    <Row title={copy.onboardingMoreServersTitle(locale)} detail={copy.onboardingMoreServersDetail(locale, { page: copy.settingsPageServers(locale) })} />
  </RowGroup>
);

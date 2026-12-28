import { InfoTip } from '@/components/InfoTip';
import { Row } from '@/components/Rows';
import { Switch } from '@/components/ui/switch';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import type { StepProps } from './FleetSetupPage.tsx';

const locale = navigator.language;

/** Whether there is a last review. */
export const LeadRow = ({ draft, setup }: Pick<StepProps, 'draft' | 'setup'>) => (
  <Row title={<>{copy.fleetSetupLeadSwitch(locale)}<InfoTip>{copy.fleetTipLead(locale)}</InfoTip></>} detail={copy.fleetSetupLeadSwitchDetail(locale)}>
    <Switch aria-label={copy.fleetSetupLeadSwitch(locale)} checked={draft.lead} onCheckedChange={(lead) => setup.change({ lead })} />
  </Row>
);

import { CopyLine } from '@/components/CopyLine';
import { Row, RowGroup } from '@/components/Rows';
import { Button } from '@/components/ui/button';
import * as copy from '../../../../../src/client/copy/copy.generated.ts';
import { harnesses, installOf, type Harness } from './account-words.ts';

const locale = navigator.language;

export const InstallPage = ({ page, children }: { page: string; children: string }) => <Button size="sm" variant="secondary" nativeButton={false} render={<a href={page} target="_blank" rel="noreferrer noopener" />}>{children}</Button>;

/** How a program that is not here is installed, for the person to do it. */
export function InstallGroup({ harness }: { harness: Harness }) {
  const install = installOf(harness);
  if (install === undefined) return null;
  return (
    <RowGroup title={copy.providersInstallTitle(locale)} note={copy.providersInstallFooter(locale)}>
      <Row title={copy.providersInstallPage(locale)} detail={new URL(install.page).host} below={install.command && <CopyLine label={harnesses[harness].name} text={install.command} />}><InstallPage page={install.page}>{copy.providersInstallOpenPage(locale)}</InstallPage></Row>
    </RowGroup>
  );
}

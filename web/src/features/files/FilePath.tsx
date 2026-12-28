import { Fragment } from 'react';
import { Breadcrumb, BreadcrumbEllipsis, BreadcrumbItem, BreadcrumbLink, BreadcrumbList, BreadcrumbPage, BreadcrumbSeparator } from '@/components/ui/breadcrumb';
import { Button } from '@/components/ui/button';
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu';
import * as copy from '../../../../src/client/copy/copy.generated.ts';
import { foldersOf, nameOf } from '../../core/files/tree.ts';

const locale = navigator.language;

/** Where what is shown is, and the way to the folders over it: the first and the last are in sight, the others in a menu. */
export function FilePath({ path, root, open }: { path: string; root: string; open(folder: string): void }) {
  const above = path === '' ? [] : ['', ...foldersOf(path)];
  const between = above.slice(1, -1);
  const shown = [above[0], ...(above.length > 1 ? [above.at(-1)] : [])].filter((one) => one !== undefined);
  const words = (folder: string) => (folder === '' ? root : nameOf(folder));
  return (
    <Breadcrumb aria-label={copy.explorerPath(locale)} className="min-w-0 flex-1">
      <BreadcrumbList className="flex-nowrap gap-1 text-sm sm:gap-1">
        {shown.map((folder, at) => (
          <Fragment key={folder}>
            {at === 1 && between.length > 0 && (
              <>
                <BreadcrumbItem>
                  <DropdownMenu>
                    <DropdownMenuTrigger render={<Button variant="ghost" size="icon-xs" aria-label={copy.explorerPathHidden(locale)} title={copy.explorerPathHidden(locale)} />}><BreadcrumbEllipsis /></DropdownMenuTrigger>
                    <DropdownMenuContent align="start">{between.map((one) => <DropdownMenuItem key={one} onClick={() => open(one)}>{words(one)}</DropdownMenuItem>)}</DropdownMenuContent>
                  </DropdownMenu>
                </BreadcrumbItem>
                <BreadcrumbSeparator />
              </>
            )}
            <BreadcrumbItem className="min-w-0"><BreadcrumbLink className="truncate" render={<button type="button" onClick={() => open(folder)} />}>{words(folder)}</BreadcrumbLink></BreadcrumbItem>
            <BreadcrumbSeparator />
          </Fragment>
        ))}
        <BreadcrumbItem className="min-w-0"><BreadcrumbPage className="truncate" title={path}>{words(path)}</BreadcrumbPage></BreadcrumbItem>
      </BreadcrumbList>
    </Breadcrumb>
  );
}

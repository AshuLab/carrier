import { toast } from '@/components/ui/toast';
import * as copy from '../../../../src/client/copy/copy.generated.ts';

export const copyPath = (path: string) => navigator.clipboard.writeText(path).then(() => toast.add({ title: copy.explorerPathCopied(navigator.language) }));

import { CSPProvider } from '@base-ui/react/csp-provider';
import type { ReactNode } from 'react';
import { Toaster } from '@/components/ui/toast';
import { TooltipProvider } from '@/components/ui/tooltip';

/** What every component needs around it. The page's policy refuses a `<style>` put in it, so `index.css` has what Base UI would put there. */
export function Providers({ children }: { children: ReactNode }) {
  return (
    <CSPProvider disableStyleElements>
      <TooltipProvider>
        <Toaster>{children}</Toaster>
      </TooltipProvider>
    </CSPProvider>
  );
}

import { accountList } from './accounts.ts';
import { capabilities } from './capabilities.ts';
import { hostList } from './host.ts';
import { htmlShow } from './html.ts';
import { projectList } from './projects.ts';
import { providerRunList, providerRunStart, providerRunStop, providerRunWait } from './provider-run.ts';
import { sessionRead } from './read.ts';
import { sessionCreate, sessionList, sessionSend, sessionStop, sessionWait } from './sessions.ts';

/** Every tool of the sessions MCP: what the host serves, and what `../instructions.ts` has to name. */
export const mcpTools = [capabilities, sessionRead, hostList, accountList, providerRunStart, providerRunWait, providerRunList, providerRunStop, sessionList, projectList, sessionCreate, sessionSend, sessionStop, sessionWait, htmlShow];

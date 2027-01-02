import { readFileSync } from 'node:fs'
import { defineConfig } from 'vitepress'

// The version of the app is the one of the repository's package.json, so a release changes the site with no edit here.
const version: string = JSON.parse(readFileSync(new URL('../../package.json', import.meta.url), 'utf8')).version

// SITE_BASE is '/carrier/' when it is served from GitHub Pages under the repo's name, '/' otherwise.
export default defineConfig({
  title: 'Carrier',
  description: 'Your coding agents, on your own machines, in one Mac app.',
  base: process.env.SITE_BASE ?? '/',
  cleanUrls: true,
  lastUpdated: true,
  head: [['link', { rel: 'icon', href: '/carrier-logo.png' }]],
  themeConfig: {
    logo: '/carrier-logo.png',
    siteTitle: false,
    appVersion: version,
    nav: [
      { text: 'Mac', link: '/mac/get-started/install', activeMatch: '^/mac/' },
      { text: 'iPhone & iPad', link: '/iphone/', activeMatch: '^/iphone/' },
      { text: 'Web & desktop', link: '/web/', activeMatch: '^/web/' },
      { text: 'Server', link: '/server/', activeMatch: '^/server/' },
      { text: 'Fleet', link: '/fleet/start/what-is-fleet', activeMatch: '^/fleet/' },
      { text: 'Changelog', link: 'https://github.com/AshuLab/carrier/blob/main/CHANGELOG.md' },
      { text: `v${version}`, link: `https://github.com/AshuLab/carrier/releases/tag/v${version}` },
    ],
    // One sidebar per section. In each, one group per area; a new page is a file plus a line here.
    sidebar: {
      // the product's own page sits above the sections, and leads into each
      '/what-is-carrier': [
        {
          items: [
            { text: 'What is Carrier', link: '/what-is-carrier' },
            { text: 'Carrier for Mac', link: '/mac/get-started/install' },
            { text: 'Carrier for iPhone and iPad', link: '/iphone/' },
            { text: 'Carrier in the browser and on the desktop', link: '/web/' },
            { text: 'Carrier server', link: '/server/' },
            { text: 'Fleet', link: '/fleet/start/what-is-fleet' },
          ],
        },
      ],
      '/mac/': [
        {
          text: 'Get started',
          collapsed: true,
          items: [
            { text: 'What is Carrier', link: '/what-is-carrier' },
            { text: 'Install', link: '/mac/get-started/install' },
            { text: 'Upgrade and uninstall', link: '/mac/get-started/upgrade-and-uninstall' },
            { text: 'First run', link: '/mac/get-started/first-run' },
            { text: 'Your first session', link: '/mac/get-started/first-session' },
            { text: 'Tour of the window', link: '/mac/get-started/tour' },
          ],
        },
        {
          text: 'Sessions',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/sessions/' },
            {
              text: 'Start',
              collapsed: true,
              items: [
                { text: 'Start a session', link: '/mac/sessions/start/start-a-session' },
                { text: 'Where a session works', link: '/mac/sessions/start/where-a-session-works' },
                { text: 'Scratch sessions', link: '/mac/sessions/start/scratch-sessions' },
                { text: 'Permission levels', link: '/mac/sessions/start/permission-levels' },
                { text: 'Your instructions', link: '/mac/sessions/start/your-instructions' },
              ],
            },
            {
              text: 'Keep them tidy',
              collapsed: true,
              items: [
                { text: 'Find your sessions', link: '/mac/sessions/organize/find-your-sessions' },
                { text: 'Pin, snooze and archive', link: '/mac/sessions/organize/pin-snooze-archive' },
                { text: 'A session\'s menu', link: '/mac/sessions/organize/session-menu' },
                { text: 'Sleep, archive and delete by the clock', link: '/mac/sessions/organize/session-clock' },
                { text: 'Delete a session', link: '/mac/sessions/organize/delete' },
                { text: 'Status of a session', link: '/mac/sessions/organize/status' },
              ],
            },
            {
              text: 'Branch out',
              collapsed: true,
              items: [
                { text: 'Fork a session', link: '/mac/sessions/branch-out/fork' },
                { text: 'Switch agent or model', link: '/mac/sessions/branch-out/switch-agent' },
                { text: 'Hand a task to another agent', link: '/mac/sessions/branch-out/hand-off' },
              ],
            },
          ],
        },
        {
          text: 'The conversation',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/conversation/' },
            {
              text: 'Read what happens',
              collapsed: true,
              items: [
                { text: 'Read an answer', link: '/mac/conversation/read/read-an-answer' },
                { text: 'The line under a message', link: '/mac/conversation/read/under-a-message' },
                { text: 'Tool calls and work', link: '/mac/conversation/read/tool-calls' },
                { text: 'Pages an agent shows', link: '/mac/conversation/read/html-pages' },
                { text: 'Approvals and questions', link: '/mac/conversation/read/approvals-and-questions' },
                { text: 'Subagents, processes and other sessions', link: '/mac/conversation/read/subagents-and-background' },
              ],
            },
            {
              text: 'Steer it',
              collapsed: true,
              items: [
                { text: 'Stop, continue and try again', link: '/mac/conversation/steer/stop-and-continue' },
                { text: 'Steer a running turn', link: '/mac/conversation/steer/steer-a-turn' },
                { text: 'Reply to part of an answer', link: '/mac/conversation/steer/reply' },
                { text: 'Move around a long conversation', link: '/mac/conversation/steer/move-around' },
                { text: 'Files the agent names', link: '/mac/conversation/steer/file-links' },
              ],
            },
            {
              text: 'Context',
              collapsed: true,
              items: [
                { text: '/clear and compaction', link: '/mac/conversation/context/context-and-compaction' },
                { text: 'Context and limits', link: '/mac/conversation/context/context-and-limits' },
              ],
            },
          ],
        },
        {
          text: 'The message box',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/message-box/' },
            { text: 'Drafts', link: '/mac/message-box/drafts' },
            { text: 'Your sent messages', link: '/mac/message-box/sent-messages' },
            { text: 'Attachments', link: '/mac/message-box/attachments' },
            { text: 'Pasted text and code blocks', link: '/mac/message-box/pasted-text-and-code' },
            { text: 'Commands', link: '/mac/message-box/commands' },
            { text: 'Mention an agent, a session or a host', link: '/mac/message-box/mentions' },
            { text: 'Write while it works', link: '/mac/message-box/queue' },
          ],
        },
        {
          text: 'Files',
          collapsed: true,
          items: [
            { text: 'Browse a session\'s files', link: '/mac/files/' },
            { text: 'Changes and diffs', link: '/mac/files/changes' },
            { text: 'Preview a file', link: '/mac/files/preview' },
            { text: 'Find a file', link: '/mac/files/find-a-file' },
          ],
        },
        {
          text: 'Terminal',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/terminal/' },
            { text: 'Tabs and splits', link: '/mac/terminal/tabs-and-splits' },
            { text: 'Blocks and the command line', link: '/mac/terminal/blocks-and-command-line' },
            { text: 'Standalone terminals and groups', link: '/mac/terminal/standalone-and-groups' },
            { text: 'Templates', link: '/mac/terminal/templates' },
            { text: 'Terminal in a session', link: '/mac/terminal/in-a-session' },
            { text: 'Terminal settings', link: '/mac/terminal/settings' },
          ],
        },
        {
          text: 'Projects',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/projects/' },
            { text: 'Add or clone a project', link: '/mac/projects/add-or-clone' },
            { text: 'Create a new project', link: '/mac/projects/new-project' },
            { text: 'A project\'s page and defaults', link: '/mac/projects/project-page' },
            { text: 'Project actions', link: '/mac/projects/actions' },
            { text: 'Worktrees and branches', link: '/mac/projects/worktrees-and-branches' },
            { text: 'Projects folder', link: '/mac/projects/projects-folder' },
          ],
        },
        {
          text: 'Dictation',
          collapsed: true,
          items: [
            { text: 'Dictate in Carrier', link: '/mac/dictation/in-carrier' },
            { text: 'Dictate in any app', link: '/mac/dictation/in-any-app' },
            { text: 'History, models and cleanup', link: '/mac/dictation/history-models-cleanup' },
          ],
        },
        {
          text: 'Calls',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/calls/' },
            { text: 'Make a call', link: '/mac/calls/make-a-call' },
            { text: 'Follow a call', link: '/mac/calls/during-a-call' },
            { text: 'Find an old call', link: '/mac/calls/history' },
            { text: 'Voices and settings', link: '/mac/calls/voices-and-settings' },
          ],
        },
        {
          text: 'Usage',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/usage/' },
            { text: 'Live quotas', link: '/mac/usage/live-quotas' },
            { text: 'Consumption and cost', link: '/mac/usage/consumption' },
            { text: 'Price a model', link: '/mac/usage/price-a-model' },
          ],
        },
        {
          text: 'Remote Hosts',
          collapsed: true,
          items: [
            { text: 'Add a remote host', link: '/mac/remote-hosts/add-remote-host' },
            { text: 'Work on another host', link: '/mac/remote-hosts/work-on-another-host' },
            { text: 'Hand work to another host', link: '/mac/remote-hosts/hand-work-to-another-host' },
            { text: 'When a host is offline', link: '/mac/remote-hosts/offline' },
          ],
        },
        {
          text: 'Your Mac',
          collapsed: true,
          items: [
            { text: 'Menu bar and Dock', link: '/mac/your-mac/menu-bar-and-dock' },
            { text: 'Notifications', link: '/mac/your-mac/notifications' },
            { text: 'Live Activity', link: '/mac/your-mac/live-activity' },
            { text: 'Keep awake', link: '/mac/your-mac/keep-awake' },
            { text: 'Command palette', link: '/mac/your-mac/command-palette' },
            { text: 'Updates', link: '/mac/your-mac/updates' },
            { text: 'Accessibility', link: '/mac/your-mac/accessibility' },
            { text: 'Keyboard shortcuts', link: '/mac/your-mac/keyboard-shortcuts' },
          ],
        },
        {
          text: 'Settings',
          collapsed: true,
          items: [
            { text: 'Overview', link: '/mac/settings/' },
            { text: 'General', link: '/mac/settings/general' },
            { text: 'Chat', link: '/mac/settings/chat' },
            { text: 'Sessions', link: '/mac/settings/sessions' },
            { text: 'Appearance', link: '/mac/settings/appearance' },
            { text: 'Audio', link: '/mac/settings/audio' },
            { text: 'Sidebar', link: '/mac/settings/sidebar' },
            { text: 'Keybindings', link: '/mac/settings/keybindings' },
            { text: 'Permissions', link: '/mac/settings/permissions' },
            { text: 'About', link: '/mac/settings/about' },
          ],
        },
      ],
      '/iphone/': [
        {
          text: 'Carrier for iPhone and iPad',
          items: [
            { text: 'Overview', link: '/iphone/' },
            { text: 'What it does not do', link: '/iphone/limits' },
          ],
        },
        {
          text: 'Get started',
          collapsed: false,
          items: [
            { text: 'Build and install the app', link: '/iphone/start/install' },
            { text: 'Set up on first launch', link: '/iphone/start/first-launch' },
            { text: 'Find your way around', link: '/iphone/start/tour' },
            { text: 'On an iPad or an iPhone Duo', link: '/iphone/start/wide-screen' },
          ],
        },
        {
          text: 'Remote Hosts',
          collapsed: false,
          items: [
            { text: 'Add a host', link: '/iphone/hosts/add-a-host' },
            { text: 'Your hosts', link: '/iphone/hosts/your-hosts' },
            { text: 'A host\'s page', link: '/iphone/hosts/host-page' },
            { text: 'A host\'s usage', link: '/iphone/hosts/usage' },
            { text: 'When a host does not connect', link: '/iphone/hosts/when-a-host-wont-connect' },
            { text: 'With no connection', link: '/iphone/hosts/offline' },
          ],
        },
        {
          text: 'Sessions',
          collapsed: false,
          items: [
            { text: 'Find your sessions', link: '/iphone/sessions/your-sessions' },
            { text: 'Snoozed and Archive', link: '/iphone/sessions/snoozed-and-archive' },
            { text: 'Start a session', link: '/iphone/sessions/start-a-session' },
            { text: 'Where it runs', link: '/iphone/sessions/where-it-runs' },
            { text: 'Drafts', link: '/iphone/sessions/drafts' },
          ],
        },
        {
          text: 'Fleet',
          collapsed: false,
          items: [
            { text: 'Follow Fleet from the phone', link: '/iphone/fleet/follow-epics' },
            { text: 'Answer or resume an epic', link: '/iphone/fleet/answer-and-resume' },
            { text: 'Pause and resume Fleet', link: '/iphone/fleet/hosts' },
          ],
        },
        {
          text: 'Projects',
          collapsed: false,
          items: [
            { text: 'Find your projects', link: '/iphone/projects/your-projects' },
            { text: 'A project\'s page', link: '/iphone/projects/project-page' },
          ],
        },
        {
          text: 'Chat',
          collapsed: false,
          items: [
            { text: 'Read and write in a chat', link: '/iphone/chat/the-chat' },
            { text: 'Commands and mentions', link: '/iphone/chat/commands-and-mentions' },
            { text: 'Attach photos and files', link: '/iphone/chat/attachments' },
            { text: 'Send something from another app', link: '/iphone/chat/share-from-another-app' },
            { text: 'The session menu and card', link: '/iphone/chat/session-actions' },
            { text: 'Work in the background', link: '/iphone/chat/background-work' },
            { text: 'A step\'s whole output or diff', link: '/iphone/chat/step-detail' },
            { text: 'Answer what a session waits for', link: '/iphone/chat/approvals' },
          ],
        },
        {
          text: 'Calls',
          collapsed: false,
          items: [
            { text: 'Call Carrier from the phone', link: '/iphone/calls/make-a-call' },
            { text: 'Follow a call', link: '/iphone/calls/during-a-call' },
            { text: 'Who answers and how it sounds', link: '/iphone/calls/choose-the-voice' },
          ],
        },
        {
          text: 'Settings',
          collapsed: false,
          items: [
            { text: 'Appearance, chat and the list', link: '/iphone/settings/look-and-behavior' },
            { text: 'Lock with Face ID', link: '/iphone/settings/face-id' },
            { text: 'Accessibility', link: '/iphone/settings/accessibility' },
          ],
        },
      ],
      '/web/': [
        {
          text: 'In the browser and on the desktop',
          items: [
            { text: 'Overview', link: '/web/' },
            { text: 'What it does not do', link: '/web/limits' },
          ],
        },
        {
          text: 'Get started',
          collapsed: false,
          items: [
            { text: 'Open Carrier in the browser', link: '/web/start/open-in-the-browser' },
            { text: 'Install Carrier Desktop', link: '/web/start/install-the-desktop-app' },
            { text: 'Update it', link: '/web/start/updates' },
          ],
        },
        {
          text: 'Use it',
          collapsed: false,
          items: [
            { text: 'Dictate and call', link: '/web/use/dictation-and-calls' },
            { text: 'Use other hosts', link: '/web/use/other-hosts' },
            { text: 'Notifications', link: '/web/use/notifications' },
            { text: 'What the browser keeps', link: '/web/use/storage-and-offline' },
            { text: 'Who can open it', link: '/web/use/privacy' },
          ],
        },
      ],
      '/server/': [
        {
          text: 'Carrier server',
          collapsed: false,
          items: [
            { text: 'Overview', link: '/server/' },
          ],
        },
        {
          text: 'Run it',
          collapsed: false,
          items: [
            { text: 'Your Mac\'s server', link: '/server/run-it/this-macs-server' },
            { text: 'Run a headless server', link: '/server/run-it/headless-server' },
            { text: 'Set up a server without the app', link: '/server/run-it/set-up-with-no-app' },
            { text: 'Keep it running', link: '/server/run-it/keep-it-running' },
          ],
        },
        {
          text: 'Open it to other devices',
          collapsed: false,
          items: [
            { text: 'Let other devices connect', link: '/server/open-your-server/let-devices-connect' },
            { text: 'Connect a phone with the server code', link: '/server/open-your-server/server-code' },
            { text: 'Connect with Tailscale', link: '/server/open-your-server/tailscale' },
            { text: 'Connect with SSH', link: '/server/open-your-server/ssh' },
          ],
        },
        {
          text: 'Devices and access',
          collapsed: false,
          items: [
            { text: 'Devices that use your server', link: '/server/devices-and-access/devices' },
            { text: 'The network map', link: '/server/devices-and-access/network-map' },
            { text: 'The access token', link: '/server/devices-and-access/access-token' },
          ],
        },
        {
          text: 'Agents and accounts',
          collapsed: false,
          items: [
            { text: 'Connect your agents', link: '/server/agents/connect-your-agents' },
            { text: 'Chat with another agent', link: '/server/agents/other-agents' },
            { text: 'Agents, accounts and roles', link: '/server/agents/agents-accounts-roles' },
            { text: 'Providers and accounts', link: '/server/agents/providers-and-accounts' },
            { text: 'Customize an account', link: '/server/agents/customize-an-account' },
            { text: 'Several accounts of one tool', link: '/server/agents/several-accounts' },
            { text: 'Local models', link: '/server/agents/local-models' },
            { text: 'Session titles', link: '/server/agents/session-titles' },
            { text: 'Carrier\'s tools for your agents', link: '/server/agents/carriers-tools' },
          ],
        },
        {
          text: 'From the terminal',
          collapsed: false,
          items: [
            { text: 'Use Carrier from the terminal', link: '/server/terminal/from-the-terminal' },
            { text: 'Usage from the terminal', link: '/server/terminal/usage-from-the-terminal' },
          ],
        },
        {
          text: 'Reference',
          collapsed: false,
          items: [
            { text: 'Command line', link: '/server/reference/command-line' },
            { text: 'Configuration files', link: '/server/reference/configuration' },
            { text: 'Where Carrier keeps things', link: '/server/reference/files-and-folders' },
            { text: 'Troubleshooting', link: '/server/reference/troubleshooting' },
            { text: 'Security', link: '/server/reference/security' },
            { text: 'Privacy and data', link: '/server/reference/privacy-and-data' },
            { text: 'Glossary', link: '/server/reference/glossary' },
          ],
        },
      ],
      '/fleet/': [
        {
          text: 'Start',
          collapsed: false,
          items: [
            { text: 'What is Fleet', link: '/fleet/start/what-is-fleet' },
            { text: 'What you need', link: '/fleet/start/what-you-need' },
            { text: 'Prepare a repo', link: '/fleet/start/prepare-a-repo' },
            { text: 'Set up Fleet', link: '/fleet/start/set-up' },
            { text: 'Check your setup', link: '/fleet/start/check-your-setup' },
            { text: 'Start, pause and stop Fleet', link: '/fleet/start/start-pause-stop' },
          ],
        },
        {
          text: 'How it works',
          collapsed: false,
          items: [
            { text: 'How an epic goes', link: '/fleet/how-it-works/how-an-epic-goes' },
            { text: 'Triage a small issue', link: '/fleet/how-it-works/triage' },
            { text: 'Slots and slices', link: '/fleet/how-it-works/slots-and-slices' },
          ],
        },
        {
          text: 'Roles and agents',
          collapsed: false,
          items: [
            { text: 'Roles overview', link: '/fleet/roles/roles-overview' },
            { text: 'Author', link: '/fleet/roles/author' },
            { text: 'Reviewers and parallel reviewers', link: '/fleet/roles/reviewers' },
            { text: 'Lead reviewer', link: '/fleet/roles/lead-reviewer' },
            { text: 'Identities and bots', link: '/fleet/roles/identities' },
            { text: 'Persona', link: '/fleet/roles/persona' },
            { text: 'Skills', link: '/fleet/roles/skills' },
            { text: 'Write your own skill', link: '/fleet/roles/write-a-skill' },
            { text: 'When an agent runs out of tokens', link: '/fleet/roles/failover' },
            { text: 'Roles per repo', link: '/fleet/roles/roles-per-repo' },
          ],
        },
        {
          text: 'Run it',
          collapsed: false,
          items: [
            { text: 'Watching repos', link: '/fleet/run-it/watching-repos' },
            { text: 'Limits and behavior', link: '/fleet/run-it/limits-and-behavior' },
            { text: 'Follow an epic', link: '/fleet/run-it/follow-an-epic' },
            { text: 'The terminal panel', link: '/fleet/run-it/terminal-panel' },
            { text: 'Ready for test', link: '/fleet/run-it/ready-for-test' },
            { text: 'When an epic stops', link: '/fleet/run-it/when-an-epic-stops' },
            { text: 'Cancel and clean up', link: '/fleet/run-it/cancel-and-cleanup' },
            { text: 'Fleet labels', link: '/fleet/run-it/labels' },
          ],
        },
      ],
    },
    socialLinks: [{ icon: 'github', link: 'https://github.com/AshuLab/carrier' }],
    search: { provider: 'local' },
    editLink: {
      pattern: 'https://github.com/AshuLab/carrier/edit/main/website/:path',
      text: 'Edit this page on GitHub',
    },
    footer: { message: 'Released under the MIT License.' },
  },
})

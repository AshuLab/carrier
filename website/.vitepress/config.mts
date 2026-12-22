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
      { text: 'Docs', link: '/get-started/what-is-carrier', activeMatch: '^/(get-started|sessions|conversation|message-box|files|terminal|projects|dictation|usage|fleet|server|iphone|agents|your-mac|settings|reference)/' },
      { text: 'Features', link: '/features' },
      { text: 'Changelog', link: 'https://github.com/AshuLab/carrier/blob/main/CHANGELOG.md' },
      { text: `v${version}`, link: `https://github.com/AshuLab/carrier/releases/tag/v${version}` },
    ],
    // One group per area of the app. A new page is a file plus a line here.
    sidebar: [
      {
        text: 'Get started',
        collapsed: true,
        items: [
          { text: 'What is Carrier', link: '/get-started/what-is-carrier' },
          { text: 'Install', link: '/get-started/install' },
          { text: 'Upgrade and uninstall', link: '/get-started/upgrade-and-uninstall' },
          { text: 'Connect your agents', link: '/get-started/connect-your-agents' },
          { text: 'First run', link: '/get-started/first-run' },
          { text: 'Your first session', link: '/get-started/first-session' },
          { text: 'Tour of the window', link: '/get-started/tour' },
          { text: 'Use Carrier from the terminal', link: '/get-started/from-the-terminal' },
        ],
      },
      {
        text: 'Sessions',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/sessions/' },
          {
            text: 'Start',
            collapsed: true,
            items: [
              { text: 'Start a session', link: '/sessions/start/start-a-session' },
              { text: 'Where a session works', link: '/sessions/start/where-a-session-works' },
              { text: 'Scratch sessions', link: '/sessions/start/scratch-sessions' },
              { text: 'Permission levels', link: '/sessions/start/permission-levels' },
            ],
          },
          {
            text: 'Keep them tidy',
            collapsed: true,
            items: [
              { text: 'Find your sessions', link: '/sessions/organize/find-your-sessions' },
              { text: 'Pin, snooze and archive', link: '/sessions/organize/pin-snooze-archive' },
              { text: 'Sleep, archive and delete by the clock', link: '/sessions/organize/session-clock' },
              { text: 'Delete a session', link: '/sessions/organize/delete' },
              { text: 'Status of a session', link: '/sessions/organize/status' },
            ],
          },
          {
            text: 'Branch out',
            collapsed: true,
            items: [
              { text: 'Fork a session', link: '/sessions/branch-out/fork' },
              { text: 'Switch agent or model', link: '/sessions/branch-out/switch-agent' },
              { text: 'Hand a task to another agent', link: '/sessions/branch-out/hand-off' },
            ],
          },
        ],
      },
      {
        text: 'The conversation',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/conversation/' },
          {
            text: 'Read what happens',
            collapsed: true,
            items: [
              { text: 'Read an answer', link: '/conversation/read/read-an-answer' },
              { text: 'The line under a message', link: '/conversation/read/under-a-message' },
              { text: 'Tool calls and work', link: '/conversation/read/tool-calls' },
              { text: 'Approvals and questions', link: '/conversation/read/approvals-and-questions' },
              { text: 'Subagents, processes and other sessions', link: '/conversation/read/subagents-and-background' },
            ],
          },
          {
            text: 'Steer it',
            collapsed: true,
            items: [
              { text: 'Stop, continue and try again', link: '/conversation/steer/stop-and-continue' },
              { text: 'Reply to part of an answer', link: '/conversation/steer/reply' },
              { text: 'Move around a long conversation', link: '/conversation/steer/move-around' },
              { text: 'Files the agent names', link: '/conversation/steer/file-links' },
            ],
          },
          {
            text: 'Context',
            collapsed: true,
            items: [
              { text: '/clear and compaction', link: '/conversation/context/context-and-compaction' },
              { text: 'Context and limits', link: '/conversation/context/context-and-limits' },
            ],
          },
        ],
      },
      {
        text: 'The message box',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/message-box/' },
          { text: 'Drafts', link: '/message-box/drafts' },
          { text: 'Your sent messages', link: '/message-box/sent-messages' },
          { text: 'Attachments', link: '/message-box/attachments' },
          { text: 'Pasted text and code blocks', link: '/message-box/pasted-text-and-code' },
          { text: 'Commands', link: '/message-box/commands' },
          { text: 'Mention an agent or a session', link: '/message-box/mentions' },
          { text: 'Write while it works', link: '/message-box/queue' },
        ],
      },
      {
        text: 'Files',
        collapsed: true,
        items: [
          { text: 'Browse a session\'s files', link: '/files/' },
          { text: 'Changes and diffs', link: '/files/changes' },
          { text: 'Find a file', link: '/files/find-a-file' },
        ],
      },
      {
        text: 'Terminal',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/terminal/' },
          { text: 'Tabs and splits', link: '/terminal/tabs-and-splits' },
          { text: 'Standalone terminals and groups', link: '/terminal/standalone-and-groups' },
          { text: 'Templates', link: '/terminal/templates' },
          { text: 'Terminal in a session', link: '/terminal/in-a-session' },
          { text: 'Terminal settings', link: '/terminal/settings' },
        ],
      },
      {
        text: 'Projects',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/projects/' },
          { text: 'Add or clone a project', link: '/projects/add-or-clone' },
          { text: 'Create a new project', link: '/projects/new-project' },
          { text: 'A project\'s page and defaults', link: '/projects/project-page' },
          { text: 'Project actions', link: '/projects/actions' },
          { text: 'Worktrees and branches', link: '/projects/worktrees-and-branches' },
          { text: 'Projects folder', link: '/projects/projects-folder' },
        ],
      },
      {
        text: 'Dictation',
        collapsed: true,
        items: [
          { text: 'Dictate in Carrier', link: '/dictation/in-carrier' },
          { text: 'Dictate in any app', link: '/dictation/in-any-app' },
          { text: 'History, models and cleanup', link: '/dictation/history-models-cleanup' },
        ],
      },
      {
        text: 'Usage',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/usage/' },
          { text: 'Live quotas', link: '/usage/live-quotas' },
          { text: 'Consumption and cost', link: '/usage/consumption' },
          { text: 'Price a model', link: '/usage/price-a-model' },
          { text: 'Usage from the terminal', link: '/usage/from-the-terminal' },
        ],
      },
      {
        text: 'Fleet',
        collapsed: true,
        items: [
          {
            text: 'Start',
            collapsed: true,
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
            collapsed: true,
            items: [
              { text: 'How an epic goes', link: '/fleet/how-it-works/how-an-epic-goes' },
              { text: 'Slots and slices', link: '/fleet/how-it-works/slots-and-slices' },
            ],
          },
          {
            text: 'Roles and agents',
            collapsed: true,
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
            collapsed: true,
            items: [
              { text: 'Watching repos', link: '/fleet/run-it/watching-repos' },
              { text: 'Limits and behavior', link: '/fleet/run-it/limits-and-behavior' },
              { text: 'Follow an epic', link: '/fleet/run-it/follow-an-epic' },
              { text: 'The terminal panel', link: '/fleet/run-it/terminal-panel' },
              { text: 'Ready for test', link: '/fleet/run-it/ready-for-test' },
              { text: 'When an epic stops', link: '/fleet/run-it/when-an-epic-stops' },
            ],
          },
        ],
      },
      {
        text: 'Server and machines',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/server/' },
          {
            text: 'Open your server',
            collapsed: true,
            items: [
              { text: 'Your Mac\'s server', link: '/server/open-your-server/this-macs-server' },
              { text: 'Let other devices connect', link: '/server/open-your-server/let-devices-connect' },
              { text: 'Connect a phone with the server code', link: '/server/open-your-server/server-code' },
              { text: 'Connect with Tailscale', link: '/server/open-your-server/tailscale' },
              { text: 'Connect with SSH', link: '/server/open-your-server/ssh' },
            ],
          },
          {
            text: 'Devices and access',
            collapsed: true,
            items: [
              { text: 'Devices that use your server', link: '/server/devices-and-access/devices' },
              { text: 'The network map', link: '/server/devices-and-access/network-map' },
              { text: 'The access token', link: '/server/devices-and-access/access-token' },
            ],
          },
          {
            text: 'Use another host',
            collapsed: true,
            items: [
              { text: 'Add a remote host', link: '/server/other-hosts/add-remote-host' },
              { text: 'Work on another host', link: '/server/other-hosts/work-on-another-host' },
            ],
          },
          {
            text: 'Run it',
            collapsed: true,
            items: [
              { text: 'Run a headless server', link: '/server/run-it/headless-server' },
              { text: 'Keep it running', link: '/server/run-it/keep-it-running' },
            ],
          },
        ],
      },
      {
        text: 'Carrier for iPhone',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/iphone/' },
          { text: 'What it does not do', link: '/iphone/limits' },
          {
            text: 'Get started',
            collapsed: true,
            items: [
              { text: 'Build and install the app', link: '/iphone/start/install' },
              { text: 'Set up on first launch', link: '/iphone/start/first-launch' },
              { text: 'The four tabs', link: '/iphone/start/tour' },
            ],
          },
          {
            text: 'Remote Hosts',
            collapsed: true,
            items: [
              { text: 'Add a host', link: '/iphone/hosts/add-a-host' },
              { text: 'Your hosts', link: '/iphone/hosts/your-hosts' },
              { text: 'A host\'s page', link: '/iphone/hosts/host-page' },
              { text: 'A host\'s usage', link: '/iphone/hosts/usage' },
              { text: 'When a host does not connect', link: '/iphone/hosts/when-a-host-wont-connect' },
            ],
          },
          {
            text: 'Sessions',
            collapsed: true,
            items: [
              { text: 'Find your sessions', link: '/iphone/sessions/your-sessions' },
              { text: 'Snoozed and Archive', link: '/iphone/sessions/snoozed-and-archive' },
              { text: 'Start a session', link: '/iphone/sessions/start-a-session' },
            ],
          },
          {
            text: 'Projects',
            collapsed: true,
            items: [
              { text: 'Find your projects', link: '/iphone/projects/your-projects' },
              { text: 'A project\'s page', link: '/iphone/projects/project-page' },
            ],
          },
          {
            text: 'Chat',
            collapsed: true,
            items: [
              { text: 'Read and write in a chat', link: '/iphone/chat/the-chat' },
              { text: 'Attach photos and files', link: '/iphone/chat/attachments' },
              { text: 'The session menu and card', link: '/iphone/chat/session-actions' },
              { text: 'Work in the background', link: '/iphone/chat/background-work' },
              { text: 'A step\'s whole output or diff', link: '/iphone/chat/step-detail' },
              { text: 'Answer what a session waits for', link: '/iphone/chat/approvals' },
            ],
          },
          {
            text: 'Settings',
            collapsed: true,
            items: [
              { text: 'Appearance, chat and the list', link: '/iphone/settings/look-and-behavior' },
              { text: 'Lock with Face ID', link: '/iphone/settings/face-id' },
            ],
          },
        ],
      },
      {
        text: 'Agents and accounts',
        collapsed: true,
        items: [
          { text: 'Agents, accounts and roles', link: '/agents/agents-accounts-roles' },
          { text: 'Providers and accounts', link: '/agents/providers-and-accounts' },
          { text: 'Customize an account', link: '/agents/customize-an-account' },
          { text: 'Several accounts of one tool', link: '/agents/several-accounts' },
          { text: 'Local models', link: '/agents/local-models' },
          { text: 'Session titles', link: '/agents/session-titles' },
          { text: 'Carrier\'s tools for your agents', link: '/agents/carriers-tools' },
        ],
      },
      {
        text: 'Your Mac',
        collapsed: true,
        items: [
          { text: 'Menu bar and Dock', link: '/your-mac/menu-bar-and-dock' },
          { text: 'Notifications', link: '/your-mac/notifications' },
          { text: 'Keep awake', link: '/your-mac/keep-awake' },
          { text: 'Command palette', link: '/your-mac/command-palette' },
          { text: 'Updates', link: '/your-mac/updates' },
          { text: 'Accessibility', link: '/your-mac/accessibility' },
        ],
      },
      {
        text: 'Settings',
        collapsed: true,
        items: [
          { text: 'Overview', link: '/settings/' },
          { text: 'General', link: '/settings/general' },
          { text: 'Chat', link: '/settings/chat' },
          { text: 'Sessions', link: '/settings/sessions' },
          { text: 'Appearance', link: '/settings/appearance' },
          { text: 'Sidebar', link: '/settings/sidebar' },
          { text: 'Keybindings', link: '/settings/keybindings' },
          { text: 'Permissions', link: '/settings/permissions' },
          { text: 'About', link: '/settings/about' },
        ],
      },
      {
        text: 'Reference',
        collapsed: true,
        items: [
          { text: 'Command line', link: '/reference/command-line' },
          { text: 'Configuration files', link: '/reference/configuration' },
          { text: 'Where Carrier keeps things', link: '/reference/files-and-folders' },
          { text: 'Keyboard shortcuts', link: '/reference/keyboard-shortcuts' },
          { text: 'Fleet labels', link: '/reference/labels' },
          { text: 'Troubleshooting', link: '/reference/troubleshooting' },
          { text: 'Security', link: '/reference/security' },
          { text: 'Privacy and data', link: '/reference/privacy-and-data' },
          { text: 'Glossary', link: '/reference/glossary' },
        ],
      },
    ],
    socialLinks: [{ icon: 'github', link: 'https://github.com/AshuLab/carrier' }],
    search: { provider: 'local' },
    editLink: {
      pattern: 'https://github.com/AshuLab/carrier/edit/main/website/:path',
      text: 'Edit this page on GitHub',
    },
    footer: { message: 'Released under the MIT License.' },
  },
})

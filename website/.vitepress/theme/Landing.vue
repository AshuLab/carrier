<script setup lang="ts">
import { useData, withBase } from 'vitepress'

const { theme } = useData()

const agents = ['Claude Code', 'Codex', 'Antigravity', 'LM Studio', 'Ollama']

// The three big stories, each with its picture.
const stories = [
  {
    eyebrow: 'Sessions',
    title: 'Ten agents at work. One list that says who needs you.',
    text: 'Every session works in your folder or in a worktree of its own, so they do not step on each other. The ones waiting for you rise to the top.',
    points: ['Answer a permission or a plan in one tap', 'Fork a conversation, or switch agent in the middle of it', 'Hand a task to another agent and keep going'],
    link: '/mac/sessions/',
    linkText: 'How sessions work',
    image: '/home-approve.png',
    alt: 'Carrier on an iPhone asking to allow a command, with Yes and No buttons',
    width: 600,
    height: 1304,
    kind: 'phone',
  },
  {
    eyebrow: 'Fleet',
    title: 'Label an epic. Come back to a reviewed pull request.',
    text: 'Fleet takes the GitHub epics you mark as ready. One agent builds, another with a different identity reviews, and the first one fixes what it asks.',
    points: ['Runs unattended and resumes after a restart', 'Ends ready for you to test, or tells you why it needs you', 'Never merges: the last word is yours'],
    link: '/fleet/start/what-is-fleet',
    linkText: 'Meet Fleet',
    image: '/app-overview.png',
    alt: 'A finished epic in Fleet: its stages, the output of each review round and the merged slices',
    width: 1556,
    height: 992,
    kind: 'window',
  },
  {
    eyebrow: 'iPhone, iPad and iPhone Duo',
    title: 'Leave the desk. Keep the conversation.',
    text: 'The same sessions in your pocket, over Tailscale. On an iPad or an open iPhone Duo the list stays beside the chat, and folding keeps your place.',
    points: ['Follow the work live', 'Start a session and pick where it runs', 'Lock the app with Face ID'],
    link: '/iphone/',
    linkText: 'Carrier for iPhone and iPad',
    image: '/home-ipad.png',
    alt: 'Carrier on an iPad with the list of sessions beside a conversation',
    width: 1200,
    height: 1600,
    kind: 'tablet',
  },
]

const more = [
  { title: 'Calls', text: 'Ask out loud how your sessions are going, hear when one ends, and answer it.', link: '/mac/calls/', wide: true },
  { title: 'Every machine', text: 'Add another Mac or a Linux box and see all their sessions together.', link: '/server/', wide: true },
  { title: 'Terminal', text: 'Tabs, splits and a drawer under every session.', link: '/mac/terminal/' },
  { title: 'Files and diffs', text: 'What each session changed, without opening an editor.', link: '/mac/files/' },
  { title: 'Projects', text: 'Clone, create and clean up repos, worktrees and branches.', link: '/mac/projects/' },
  { title: 'Usage', text: 'Live quotas and history for each account.', link: '/mac/usage/' },
  { title: 'Dictation', text: 'Speak instead of typing, in Carrier or in any app.', link: '/mac/dictation/in-carrier' },
  { title: 'Your accounts', text: 'Several accounts per tool, and local models.', link: '/server/agents/connect-your-agents' },
]

const yours = [
  { title: 'Runs on your machines', text: 'Agents, repos and history live on computers you own. What a model reads goes to the provider you chose.' },
  { title: 'Your own CLIs', text: 'Carrier drives claude, codex and agy with the accounts you already pay for.' },
  { title: 'Voice stays on the Mac', text: 'Calls and dictation turn speech into text on your Mac. No audio is sent to a provider.' },
  { title: 'Open source', text: 'MIT licensed. Read it, change it, run it.' },
]
</script>

<template>
  <div class="landing">
    <ul class="agents" aria-label="Works with">
      <li v-for="agent in agents" :key="agent">{{ agent }}</li>
    </ul>

    <section v-for="(story, index) in stories" :key="story.title" class="story" :class="[story.kind + '-story', { flip: index % 2 }]">
      <div class="words">
        <p class="eyebrow">{{ story.eyebrow }}</p>
        <h2>{{ story.title }}</h2>
        <p class="lead">{{ story.text }}</p>
        <ul class="points">
          <li v-for="point in story.points" :key="point">{{ point }}</li>
        </ul>
        <a class="more-link" :href="withBase(story.link)">{{ story.linkText }} →</a>
      </div>
      <img :class="story.kind" :src="withBase(story.image)" :alt="story.alt" :width="story.width" :height="story.height" loading="lazy" />
    </section>

    <section>
      <h2 class="center">Everything around the agent, too</h2>
      <div class="grid">
        <a v-for="card in more" :key="card.title" class="card" :class="{ wide: card.wide }" :href="withBase(card.link)">
          <h3>{{ card.title }}</h3>
          <p>{{ card.text }}</p>
        </a>
      </div>
    </section>

    <section>
      <h2 class="center">Your machines, your accounts</h2>
      <div class="yours">
        <div v-for="item in yours" :key="item.title">
          <h3>{{ item.title }}</h3>
          <p>{{ item.text }}</p>
        </div>
      </div>
    </section>

    <section class="install">
      <h2>Put your agents to work</h2>
      <code>brew install --cask ashulab/tap/carrier</code>
      <p class="buttons">
        <a class="button brand" href="https://github.com/AshuLab/carrier/releases/latest">Download {{ theme.appVersion }} for Mac</a>
        <a class="button" :href="withBase('/mac/get-started/install')">Installation guide</a>
      </p>
      <p class="small">
        macOS 26 or later, and at least one of <code>claude</code>, <code>codex</code> or <code>agy</code> installed and logged in.
        Carrier is early (0.x): agents run with your permissions and no isolation, so read
        <a :href="withBase('/server/reference/security')">Security</a> first.
      </p>
    </section>
  </div>
</template>

<style scoped>
.landing {
  max-width: 1152px;
  margin: 0 auto;
  padding: 0 24px;
}
@media (min-width: 960px) {
  .landing { padding: 0 64px; }
}
section { margin-top: 112px; }
h2 {
  font-size: 30px;
  font-weight: 700;
  line-height: 1.2;
  letter-spacing: -0.02em;
  text-wrap: balance;
}
@media (min-width: 960px) {
  h2 { font-size: 40px; }
}
h3 { font-size: 16px; font-weight: 600; }
.center { text-align: center; margin-bottom: 40px; }
.agents {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 8px;
  margin-top: 40px;
}
.agents li {
  padding: 4px 14px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 999px;
  color: var(--vp-c-text-2);
  font-size: 14px;
}
.story {
  display: grid;
  gap: 40px;
  align-items: center;
  justify-items: center;
}
@media (min-width: 820px) {
  .story { grid-template-columns: 1fr 1fr; gap: 64px; }
  .story.flip .words { order: 2; }
  .story.window-story { grid-template-columns: 1.6fr 1fr; gap: 40px; }
}
.eyebrow {
  margin-bottom: 8px;
  color: var(--vp-c-brand-1);
  font-size: 14px;
  font-weight: 600;
}
.lead { margin-top: 16px; color: var(--vp-c-text-2); font-size: 18px; line-height: 1.6; }
.points { margin: 24px 0; }
.points li { position: relative; padding: 4px 0 4px 26px; }
.points li::before {
  content: '✓';
  position: absolute;
  left: 0;
  color: var(--vp-c-brand-1);
  font-weight: 700;
}
.more-link { color: var(--vp-c-brand-1); font-weight: 600; }
.story img { height: auto; }
.window { width: 100%; }
.phone,
.tablet {
  border: 6px solid #101012;
  outline: 1px solid #3a3a3f;
  box-shadow: 0 18px 40px rgb(0 0 0 / 0.35);
}
.phone { width: min(280px, 80%); border-radius: 38px; }
.tablet { width: min(420px, 100%); border-radius: 24px; }
.grid {
  display: grid;
  gap: 16px;
}
@media (min-width: 640px) {
  .grid { grid-template-columns: repeat(2, 1fr); }
}
@media (min-width: 960px) {
  .grid { grid-template-columns: repeat(6, 1fr); }
  .card { grid-column: span 2; }
  .card.wide { grid-column: span 3; }
}
.card {
  padding: 24px;
  border: 1px solid var(--vp-c-divider);
  border-radius: 16px;
  background: var(--vp-c-bg-soft);
  transition: border-color 0.2s;
}
.card:hover,
.card:focus-visible { border-color: var(--vp-c-brand-1); }
.card p,
.yours p { margin-top: 8px; color: var(--vp-c-text-2); font-size: 14px; line-height: 1.6; }
.yours {
  display: grid;
  gap: 32px;
}
@media (min-width: 640px) {
  .yours { grid-template-columns: repeat(2, 1fr); }
}
@media (min-width: 960px) {
  .yours { grid-template-columns: repeat(4, 1fr); }
}
.yours > div { border-top: 2px solid var(--vp-c-brand-3); padding-top: 16px; }
.install {
  margin-bottom: 64px;
  padding: 56px 24px;
  border-radius: 24px;
  background: var(--vp-c-brand-soft);
  text-align: center;
}
.install > code {
  display: inline-block;
  max-width: 100%;
  margin-top: 24px;
  padding: 12px 18px;
  border-radius: 10px;
  background: var(--vp-c-bg);
  font-size: 14px;
  overflow-x: auto;
  white-space: nowrap;
}
.buttons { display: flex; flex-wrap: wrap; justify-content: center; gap: 12px; margin-top: 24px; }
.button {
  padding: 10px 22px;
  border-radius: 999px;
  background: var(--vp-c-default-soft);
  font-size: 14px;
  font-weight: 600;
}
.button.brand { background: var(--vp-button-brand-bg); color: var(--vp-button-brand-text); }
.small { max-width: 560px; margin: 24px auto 0; color: var(--vp-c-text-2); font-size: 13px; line-height: 1.6; }
.small a { color: var(--vp-c-brand-1); text-decoration: underline; }
</style>

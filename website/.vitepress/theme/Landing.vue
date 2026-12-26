<script setup lang="ts">
import { useData, withBase } from 'vitepress'
import FleetRun from './FleetRun.vue'
import HomeShot from './HomeShot.vue'

const { theme } = useData()

const more = [
  { title: 'Fork and switch', text: 'Branch a conversation, or change agent in the middle of it.', link: '/mac/sessions/branch-out/fork' },
  { title: 'Terminal', text: 'Tabs, splits and a drawer under every session.', link: '/mac/terminal/' },
  { title: 'Projects', text: 'Clone, create and clean up repos, worktrees and branches.', link: '/mac/projects/' },
  { title: 'Dictation', text: 'Speak instead of typing, in Carrier or in any app.', link: '/mac/dictation/in-carrier' },
  { title: 'Accounts and local models', text: 'Several accounts per tool, plus LM Studio and Ollama.', link: '/server/agents/connect-your-agents' },
]
</script>

<template>
  <div class="landing">
    <section class="fleet">
      <div class="inner">
        <div>
          <h2>Label an epic. Come back to a reviewed pull request.</h2>
          <p class="lead">Fleet gives the work to one agent and the review to another, with its own GitHub identity. They go back and forth until it is ready for you to test, or until they need you.</p>
          <a class="button light" :href="withBase('/fleet/start/what-is-fleet')">See how Fleet works</a>
        </div>
        <FleetRun />
      </div>
    </section>

    <section class="inner devices">
      <h2>Leave the desk. Keep the conversation.</h2>
      <p class="lead">The same sessions on your iPhone, iPad and iPhone Duo, connected to your own machines over Tailscale.</p>
      <HomeShot />
      <a class="button" :href="withBase('/iphone/')">Carrier for iPhone and iPad</a>
    </section>

    <section class="inner">
      <h2>Everything around the agent, too</h2>
      <div class="bento">
        <a class="tile calls" :href="withBase('/mac/calls/')">
          <div class="wave" aria-hidden="true"><i v-for="n in 28" :key="n" :style="{ '--n': n, height: `${18 + ((n * 37) % 70)}%` }" /></div>
          <h3>Call your agents</h3>
          <p>Ask out loud how your sessions are going, hear when one ends, and answer it. Your voice is understood on your Mac.</p>
        </a>
        <a class="tile" :href="withBase('/server/')">
          <ul class="hosts" aria-hidden="true"><li>This Mac</li><li>Mac Studio</li><li>Linux box</li></ul>
          <h3>Every machine in one list</h3>
          <p>Add another Mac or a Linux box and see all their sessions together.</p>
        </a>
        <a class="tile" :href="withBase('/mac/files/')">
          <pre class="diff" aria-hidden="true"><del>- redirect('/home')</del>
<ins>+ redirect(returnTo)</ins></pre>
          <h3>See what changed</h3>
          <p>Files and diffs of each session, without opening an editor.</p>
        </a>
        <a class="tile usage" :href="withBase('/mac/usage/')">
          <div class="bars" aria-hidden="true"><i style="--w: 72%" /><i style="--w: 38%" /><i style="--w: 55%" /></div>
          <h3>Know what is left</h3>
          <p>Live quotas and history for each account, before one runs out in the middle of a task.</p>
        </a>
      </div>
      <ul class="list">
        <li v-for="item in more" :key="item.title">
          <a :href="withBase(item.link)"><strong>{{ item.title }}</strong><span>{{ item.text }}</span></a>
        </li>
      </ul>
    </section>

    <section class="inner own">
      <h2>Your machines. Your accounts. Open source.</h2>
      <p class="lead">Carrier drives the <code>claude</code>, <code>codex</code> and <code>agy</code> you already use. Your repos and history live on computers you own, and what a model reads goes only to the provider you chose. The code is MIT.</p>
    </section>

    <section class="inner install">
      <h2>Put your agents to work</h2>
      <code class="brew">brew install --cask ashulab/tap/carrier</code>
      <p class="buttons">
        <a class="button brand" href="https://github.com/AshuLab/carrier/releases/latest">Download {{ theme.appVersion }} for Mac</a>
        <a class="button" :href="withBase('/mac/get-started/install')">Installation guide</a>
      </p>
      <p class="small">
        Needs macOS 26 or later and at least one agent installed and logged in.
        Carrier is early (0.x): agents run with your permissions and no isolation, so read <a :href="withBase('/server/reference/security')">Security</a> first.
      </p>
    </section>
  </div>
</template>

<style scoped>
.landing { padding-top: 96px; }
.inner { max-width: 1152px; margin-inline: auto; padding: 0 24px; }
section + section { margin-top: 128px; }
h2 { max-width: 18ch; font-size: clamp(32px, 5vw, 56px); font-weight: 700; line-height: 1.06; letter-spacing: -0.03em; text-wrap: balance; }
h3 { font-size: 19px; font-weight: 650; letter-spacing: -0.01em; }
.lead { max-width: 58ch; margin-top: 20px; color: var(--vp-c-text-2); font-size: 18px; line-height: 1.6; text-wrap: pretty; }
.button { display: inline-block; padding: 11px 22px; border-radius: 999px; background: var(--vp-c-default-soft); font-size: 15px; font-weight: 600; transition: background-color 0.2s; }
.button:hover { background: var(--vp-c-default-3); }
.button.brand { background: var(--vp-button-brand-bg); color: #fff; }
.button.brand:hover { background: var(--vp-c-brand-2); }
.button.light { margin-top: 32px; background: #fff; color: #24104f; }
.button.light:hover { background: #e6dcff; }
a:focus-visible { outline: 2px solid var(--vp-c-brand-1); outline-offset: 3px; }

.fleet { padding: 96px 0; background: #37187a; color: #fff; }
.fleet .inner { display: grid; gap: 48px; align-items: center; }
.fleet .lead { color: #ddd0ff; }
.fleet a:focus-visible { outline-color: #fff; }

.devices { text-align: center; }
.devices h2, .devices .lead, .own h2, .own .lead, .install h2 { margin-inline: auto; }
.devices .row { margin: 56px 0 48px; }

.bento { display: grid; gap: 16px; margin-top: 48px; }
.tile { display: flex; flex-direction: column; justify-content: flex-end; min-height: 280px; padding: 28px; border-radius: 24px; background: var(--vp-c-bg-soft); transition: background-color 0.2s; }
.tile:hover { background: var(--vp-c-brand-soft); }
.tile p { max-width: 48ch; margin-top: 6px; color: var(--vp-c-text-2); font-size: 15px; line-height: 1.55; }
.tile > :first-child { margin-bottom: auto; }
.wave { display: flex; align-items: center; gap: 5px; height: 110px; }
.wave i { flex: 1; max-width: 8px; border-radius: 9px; background: var(--vp-c-brand-3); }
.tile:hover .wave i { animation: talk 0.9s ease-in-out calc(var(--n) * -0.11s) infinite alternate; }
@keyframes talk { to { transform: scaleY(0.35); } }
.hosts { display: grid; gap: 8px; }
.hosts li { padding: 8px 14px; border-radius: 10px; background: var(--vp-c-bg); font-size: 14px; font-weight: 500; }
.hosts li::before { content: ''; display: inline-block; width: 8px; height: 8px; margin-right: 10px; border-radius: 50%; background: #35b558; }
.diff { padding: 16px; border-radius: 12px; background: var(--vp-c-bg); font-family: var(--vp-font-family-mono); font-size: 14px; line-height: 1.9; overflow-x: auto; }
.diff del, .diff ins { text-decoration: none; }
.diff del { color: var(--vp-c-danger-1); }
.diff ins { color: var(--vp-c-success-1); }
.bars { display: grid; gap: 14px; padding-top: 8px; }
.bars i { height: 14px; border-radius: 9px; background: linear-gradient(90deg, var(--vp-c-brand-3) var(--w), var(--vp-c-default-soft) var(--w)); }

.list { display: grid; margin-top: 40px; }
.list a { display: grid; gap: 2px 24px; padding: 18px 4px; border-top: 1px solid var(--vp-c-divider); }
.list a:hover strong { color: var(--vp-c-brand-1); }
.list span { color: var(--vp-c-text-2); }

.own, .install { text-align: center; }
.own h2 { max-width: 22ch; }
.own code { font-family: var(--vp-font-family-mono); font-size: 0.88em; }
.install { padding-bottom: 112px; }
.brew { display: inline-block; max-width: 100%; margin-top: 32px; padding: 14px 22px; border-radius: 12px; background: var(--vp-c-bg-soft); font-family: var(--vp-font-family-mono); font-size: 15px; overflow-x: auto; white-space: nowrap; }
.buttons { display: flex; flex-wrap: wrap; justify-content: center; gap: 12px; margin-top: 24px; }
.small { max-width: 60ch; margin: 28px auto 0; color: var(--vp-c-text-2); font-size: 14px; line-height: 1.6; }
.small a { color: var(--vp-c-brand-1); text-decoration: underline; }

@media (min-width: 720px) {
  .bento { grid-template-columns: repeat(5, 1fr); }
  .tile { grid-column: span 2; }
  .calls, .usage { grid-column: span 3; }
  .list a { grid-template-columns: 260px 1fr; }
}
@media (min-width: 1000px) {
  .inner { padding: 0 64px; }
  .fleet .inner { grid-template-columns: 1fr 1fr; gap: 72px; }
}
@media (max-width: 719px) { .brew { padding: 14px; font-size: 12px; } section + section { margin-top: 88px; } .fleet { padding: 72px 0; } }
@media (prefers-reduced-motion: reduce) { .tile:hover .wave i { animation: none; } }
</style>

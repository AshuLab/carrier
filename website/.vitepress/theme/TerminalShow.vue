<script setup lang="ts">
import { withBase } from 'vitepress'
import { ref } from 'vue'

const views = [
  { id: 'blocks', title: 'Every command is a block', text: 'Copy its output, run it again, and see how long it took or that it failed.' },
  { id: 'splits', title: 'Tabs and splits', text: 'Put the server beside the tests. Drag a pane to move it, or zoom into one.' },
  { id: 'line', title: 'A command line that helps', text: 'Suggestions from your history, Tab completion, and the folder and branch in sight.' },
  { id: 'groups', title: 'Groups and templates', text: 'Save a set of terminals with its folders and commands, and open it again in one go.' },
] as const

const view = ref<(typeof views)[number]['id']>('blocks')
</script>

<template>
  <div class="show">
    <div class="picks">
      <button v-for="item in views" :key="item.id" type="button" :aria-pressed="view === item.id" @click="view = item.id">
        <strong>{{ item.title }}</strong>
        <span>{{ item.text }}</span>
      </button>
    </div>
    <div class="term" role="img" :aria-label="`Picture of the terminal: ${views.find((item) => item.id === view)!.title}`">
      <div class="tabs"><b>shop</b><span>api</span><span>notes</span></div>
      <div v-if="view === 'groups'" class="groups">
        <p>New Group from Template</p>
        <div><i style="background: #b79cff" />Shop<small>3 terminals</small></div>
        <ul>
          <li>server <code>pnpm dev</code></li>
          <li>tests <code>pnpm test --watch</code></li>
          <li>agent <code>claude</code></li>
        </ul>
        <div><i style="background: #ffb04d" />Release<small>2 terminals</small></div>
      </div>
      <div v-else class="panes" :class="{ split: view === 'splits' }">
        <div class="pane">
          <div class="block"><p>git status <small>0.1s</small></p><pre>On branch fix/login
2 files changed</pre></div>
          <div class="block bad" :class="{ on: view === 'blocks' }">
            <p>pnpm test <small>4.2s</small></p>
            <pre>1 failed, 41 passed
login keeps the return address</pre>
            <div v-if="view === 'blocks'" class="bar"><span>Copy Output</span><span>Run Again</span></div>
          </div>
          <div class="line" :class="{ on: view === 'line' }">
            <ul v-if="view === 'line'"><li>pnpm test --filter auth</li><li>pnpm test --watch</li></ul>
            <p class="chips"><span>~/shop</span><span>fix/login</span></p>
            <p>pnpm te<s>st --filter auth</s></p>
          </div>
        </div>
        <template v-if="view === 'splits'">
          <div class="pane"><p class="cmd">pnpm dev</p><pre>ready on localhost:3000
GET /login 200
GET /cart 200</pre></div>
          <div class="pane"><p class="cmd">tail -f api.log</p><pre>login ok
cart saved</pre></div>
        </template>
      </div>
    </div>
  </div>
  <a class="button" :href="withBase('/mac/terminal/')">Explore the terminal</a>
</template>

<style scoped>
.show { display: grid; gap: 24px; margin: 48px 0 32px; }
.picks { display: grid; gap: 8px; align-content: start; }
.picks button { display: grid; gap: 4px; padding: 18px 20px; border-radius: 18px; text-align: left; transition: background-color 0.2s; }
.picks button:hover { background: var(--vp-c-bg-soft); }
.picks button[aria-pressed='true'] { background: var(--vp-c-brand-soft); }
.picks button:focus-visible { outline: 2px solid var(--vp-c-brand-1); outline-offset: 2px; }
.picks strong { font-size: 17px; font-weight: 650; }
.picks span { color: var(--vp-c-text-2); font-size: 15px; line-height: 1.5; }
.term { display: flex; flex-direction: column; min-width: 0; min-height: 430px; padding: 12px; border: 1px solid #45414f; border-radius: 20px; background: #24212c; color: #edebf2; font: 13px/1.6 var(--vp-font-family-mono); }
.tabs { display: flex; gap: 4px; padding-bottom: 10px; }
.tabs > * { padding: 3px 14px; border-radius: 8px; color: #a9a6b3; font-weight: 500; }
.tabs b { background: #3b3450; color: #fff; }
.panes { display: grid; flex: 1; gap: 8px; }
.pane { display: flex; flex-direction: column; min-width: 0; padding: 14px; border-radius: 12px; background: #15131a; }
.split .line, .split .block:first-child { display: none; }
.cmd { color: #b79cff; }
pre { margin: 0; color: #a9a6b3; font: inherit; white-space: pre-wrap; }
.block { position: relative; margin: 0 -14px; padding: 10px 14px; border-bottom: 1px solid #2c2935; }
.block p { font-weight: 600; }
small { margin-left: 8px; color: #a9a6b3; font-size: 11px; font-weight: 400; }
.bad { background: #2b171c; }
.bad p { color: #ff9b9b; }
.bar { position: absolute; top: 8px; right: 10px; display: flex; gap: 2px; padding: 3px; border-radius: 9px; background: #45414f; font: 12px var(--vp-font-family-base); }
.bar span { padding: 4px 9px; border-radius: 7px; }
.bar span:last-child { background: #7c4fe0; }
.line { margin-top: auto; padding-top: 14px; }
.line ul { margin-bottom: 10px; padding: 5px; border-radius: 10px; background: #2e2a38; }
.line li { padding: 3px 9px; border-radius: 6px; }
.line li:first-child { background: #7c4fe0; }
.line s { color: #7f7b8b; text-decoration: none; }
.line.on s { color: #b0acbc; }
.chips { display: flex; gap: 6px; padding-bottom: 6px; }
.chips span { padding: 1px 9px; border-radius: 999px; background: #2e2a38; color: #cbb8ff; font-size: 12px; }
.groups { flex: 1; padding: 20px; border-radius: 12px; background: #15131a; }
.groups p { padding-bottom: 14px; color: #a9a6b3; }
.groups div { display: flex; align-items: center; padding: 8px 0; font-weight: 600; }
.groups i { width: 10px; height: 10px; margin-right: 10px; border-radius: 50%; }
.groups ul { display: grid; gap: 6px; padding: 4px 0 12px 20px; }
.groups li { display: flex; flex-wrap: wrap; justify-content: space-between; padding: 7px 12px; border-radius: 8px; background: #24212c; }
.groups code { color: #cbb8ff; }
@media (max-width: 999px) { .term { order: -1; } }
@media (min-width: 600px) {
  .split { grid-template-columns: 1fr 1fr; }
  .split .pane:first-child { grid-row: span 2; }
}
@media (min-width: 1000px) { .show { grid-template-columns: 2fr 3fr; gap: 32px; } }
</style>

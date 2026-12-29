<script setup lang="ts">
import { withBase } from 'vitepress'
import { ref } from 'vue'

const views = [
  { id: 'epic', width: 1360, height: 780, title: 'Fleet', text: 'One agent writes the change, another reviews it, and you follow every step.', link: '/fleet/start/what-is-fleet' },
  { id: 'session', width: 1240, height: 800, title: 'Sessions', text: 'Talk to any agent, with the ones that need you first in the sidebar.', link: '/mac/sessions/' },
  { id: 'terminal', width: 1100, height: 640, title: 'Terminal', text: 'Each command is a block, with the server running in the split beside it.', link: '/mac/terminal/' },
  { id: 'usage', width: 1480, height: 880, title: 'Usage', text: 'What is left on each account, and where the tokens went.', link: '/mac/usage/' },
]
const view = ref(views[0])
</script>

<template>
  <div class="tour">
    <div class="tabs">
      <button v-for="item in views" :key="item.id" type="button" :aria-pressed="view.id === item.id" @click="view = item">{{ item.title }}</button>
    </div>
    <!-- all in the page, so changing tab does not wait for a download -->
    <div class="stage">
      <img v-for="item in views" v-show="view.id === item.id" :key="item.id" :src="withBase(`/home-mac-${item.id}.webp`)" :alt="`Carrier for Mac, ${item.title}: ${item.text}`" :width="item.width" :height="item.height" />
    </div>
    <p>{{ view.text }} <a :href="withBase(view.link)">More on {{ view.title }}</a></p>
  </div>
</template>

<style scoped>
.tour { max-width: 1280px; margin: 0 auto; padding: 0 24px; text-align: center; }
.tabs { display: inline-flex; max-width: 100%; gap: 4px; margin-bottom: 24px; padding: 5px; border-radius: 999px; background: var(--vp-c-bg-soft); }
.tabs button { padding: 8px 20px; border-radius: 999px; color: var(--vp-c-text-2); font-size: 15px; font-weight: 600; transition: background-color 0.2s, color 0.2s; }
.tabs button:hover { color: var(--vp-c-text-1); }
.tabs button[aria-pressed='true'] { background: var(--vp-c-brand-3); color: #fff; }
.tabs button:focus-visible, a:focus-visible { outline: 2px solid var(--vp-c-brand-1); outline-offset: 2px; }
p { margin: 28px auto 0; color: var(--vp-c-text-2); text-wrap: balance; }
p a { color: var(--vp-c-brand-1); font-weight: 600; white-space: nowrap; }
.stage { border-radius: clamp(8px, 1.4vw, 18px); background: #1d1b22; box-shadow: 0 40px 90px -20px rgb(76 29 149 / 0.55), 0 0 0 1px #3a3a3f; overflow: hidden; }
img { width: 100%; height: auto; }
@media (max-width: 639px) {
  .tabs button { padding: 8px 13px; font-size: 14px; }
  /* the whole window would be unreadable: show it larger and let it scroll sideways */
  .stage { overflow-x: auto; }
  img { width: 760px; max-width: none; }
}
</style>

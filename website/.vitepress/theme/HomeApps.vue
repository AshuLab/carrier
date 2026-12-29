<script setup lang="ts">
import { useData, withBase } from 'vitepress'

const { theme } = useData()
const download = `https://github.com/AshuLab/carrier/releases/download/v${theme.value.appVersion}`
const file = (name: string) => `${download}/${name}-${theme.value.appVersion}`

const macs = [
  {
    name: 'The native app', image: 'mac-session', height: 800, width: 1240, needs: 'macOS 26 or later',
    text: 'Made in Swift for the Mac, with everything Carrier does. The one to pick if your Mac can run it.',
    facts: ['Its own terminal, with splits and tabs', 'Updates by itself'],
    links: [{ text: 'Apple Silicon', to: `${file('Carrier')}.dmg` }, { text: 'Intel', to: `${file('Carrier')}-intel.dmg` }],
  },
  {
    name: 'The desktop app', image: 'desktop', height: 820, width: 1280, needs: 'macOS 13 or later',
    text: 'The same work in an Electron window, for the Macs that stay on an older system. Both can be installed side by side.',
    facts: ['Sessions, Fleet, usage, dictation and calls', 'No terminals'],
    links: [{ text: 'Apple Silicon', to: `${file('Carrier-Desktop')}.dmg` }, { text: 'Intel', to: `${file('Carrier-Desktop')}-intel.dmg` }],
  },
]
</script>

<template>
  <section class="inner apps">
    <h2>One Carrier. <span>On the screen you have.</span></h2>
    <div class="macs">
      <article v-for="app in macs" :key="app.name">
        <img :src="withBase(`/home-${app.image}.webp`)" :alt="`${app.name} of Carrier: the list of sessions beside a conversation that asks to run a command`" :width="app.width" :height="app.height" loading="lazy" />
        <h3>{{ app.name }} <small>{{ app.needs }}</small></h3>
        <p>{{ app.text }}</p>
        <ul><li v-for="fact in app.facts" :key="fact">{{ fact }}</li></ul>
        <p class="links"><a v-for="link in app.links" :key="link.text" class="button" :href="link.to" :aria-label="`Download ${app.name} for ${link.text}`">{{ link.text }}</a></p>
      </article>
    </div>
    <div class="others">
      <div>
        <h3>The browser <small>Mac or Linux</small></h3>
        <p>One command opens the same Carrier in a tab, in light or dark, with nothing else to install.</p>
        <code>carrier web</code>
        <p class="links"><a :href="withBase('/web/')">Carrier in the browser</a></p>
        <h3>iPhone and iPad <small>iOS 27 or later</small></h3>
        <p>A native app that follows the sessions of all your machines. It is not in the App Store yet: you build it with Xcode.</p>
        <p class="links"><a :href="withBase('/iphone/')">Carrier for iPhone and iPad</a></p>
      </div>
      <figure>
        <div class="bar" aria-hidden="true"><i /><i /><i /><span>127.0.0.1</span></div>
        <img :src="withBase('/home-web.webp')" alt="Carrier in a browser tab, in its light colors: the list of sessions beside a conversation" width="1280" height="780" loading="lazy" />
      </figure>
    </div>
  </section>
</template>

<style scoped>
h3 small { margin-left: 8px; color: var(--vp-c-text-3); font-size: 14px; font-weight: 500; letter-spacing: 0; white-space: nowrap; }
.macs { display: grid; gap: 56px 32px; margin-top: 48px; }
img { width: 100%; height: auto; }
.macs img { aspect-ratio: 1240 / 800; object-fit: cover; border-radius: 10px; box-shadow: 0 24px 50px -20px rgb(20 8 50 / 0.6), 0 0 0 1px #3a3a3f; }
.macs h3 { margin-top: 28px; }
p { max-width: 52ch; margin-top: 8px; color: var(--vp-c-text-2); font-size: 16px; line-height: 1.6; }
ul { margin-top: 12px; font-size: 15px; line-height: 1.8; }
li::before { content: '–'; margin-right: 8px; color: var(--vp-c-text-3); }
.links { display: flex; flex-wrap: wrap; gap: 10px; margin-top: 18px; }
.links a:not(.button) { color: var(--vp-c-brand-1); font-size: 15px; font-weight: 600; }
.links .button { color: var(--vp-c-text-1); }
.others { display: grid; gap: 40px 64px; align-items: center; margin-top: 88px; }
.others div > h3:not(:first-child) { margin-top: 44px; }
code { display: inline-block; margin-top: 14px; padding: 8px 14px; border-radius: 10px; background: var(--vp-c-bg-soft); font-family: var(--vp-font-family-mono); font-size: 14px; }
figure { overflow: hidden; border-radius: 12px; background: #fff; box-shadow: 0 24px 50px -20px rgb(20 8 50 / 0.6), 0 0 0 1px rgb(120 120 130 / 0.35); }
.bar { display: flex; align-items: center; gap: 7px; padding: 10px 14px; background: #e7e7ea; }
.bar i { width: 11px; height: 11px; border-radius: 50%; background: #c3c3c9; }
.bar span { flex: 1; margin: 0 48px 0 12px; padding: 3px 12px; border-radius: 7px; background: #fff; color: #5b5b63; font-size: 12px; text-align: center; }
@media (min-width: 720px) { .macs { grid-template-columns: 1fr 1fr; } }
@media (min-width: 1000px) { .others { grid-template-columns: 2fr 3fr; } }
</style>

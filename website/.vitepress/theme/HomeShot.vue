<script setup lang="ts">
import { withBase } from 'vitepress'

const phones = [
  { image: 'list', title: 'See who needs you', text: 'Every session of every machine in one list, and which ones wait for you.' },
  { image: 'approve', title: 'Say yes from the sofa', text: 'Read the command an agent wants to run, and allow it or tell it what to do instead.' },
  { image: 'answer', title: 'Follow the whole answer', text: 'Code, tables and steps are drawn for the phone. Write back and the agent goes on.' },
]
</script>

<template>
  <div class="phones">
    <figure v-for="item in phones" :key="item.image">
      <img :src="withBase(`/home-iphone-${item.image}.webp`)" :alt="`Carrier on an iPhone: ${item.text}`" width="720" height="1565" loading="lazy" />
      <figcaption><strong>{{ item.title }}</strong>{{ item.text }}</figcaption>
    </figure>
  </div>
  <div class="wide-screens">
    <figure>
      <img :src="withBase('/home-ipad.webp')" alt="Carrier on an iPad: the list of sessions beside a conversation that waits for an answer" width="1600" height="1200" loading="lazy" />
      <figcaption><strong>iPad</strong>The list and the conversation, side by side.</figcaption>
    </figure>
    <figure>
      <img :src="withBase('/home-duo.webp')" alt="Carrier on an open iPhone Duo: the list of sessions beside a conversation" width="1400" height="985" loading="lazy" />
      <figcaption><strong>iPhone Duo</strong>Open it and the list comes in beside the chat.</figcaption>
    </figure>
  </div>
</template>

<style scoped>
.phones { display: grid; gap: 48px; margin-top: 56px; }
.wide-screens { display: grid; gap: 40px; margin: 72px 0 48px; }
/* the frame of each device, drawn here: no vendor art */
img { display: block; width: 100%; height: auto; border: 7px solid #101012; border-radius: 26px; outline: 1px solid #4a4a50; background: #000; box-shadow: 0 30px 60px -20px rgb(0 0 0 / 0.5); }
.phones img { max-width: 290px; margin: 0 auto; border-radius: 48px; }
figcaption { max-width: 34ch; margin: 24px auto 0; color: var(--vp-c-text-2); font-size: 15px; line-height: 1.55; text-align: center; text-wrap: balance; }
figcaption strong { display: block; margin-bottom: 4px; color: var(--vp-c-text-1); font-size: 18px; font-weight: 650; }
@media (min-width: 720px) {
  .phones { grid-template-columns: repeat(3, 1fr); gap: 32px; }
  .phones figure:nth-child(2) { margin-top: 48px; }
  .wide-screens { grid-template-columns: 1600fr 1478fr; gap: 32px; }
}
@media (max-width: 719px) { img { border-width: 5px; border-radius: 16px; } }
</style>

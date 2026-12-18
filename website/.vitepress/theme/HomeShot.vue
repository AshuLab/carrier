<script setup lang="ts">
import { withBase } from 'vitepress'
</script>

<template>
  <div class="home-shot">
    <img
      :src="withBase('/app-chat.png')"
      alt="A Carrier chat session: the sessions of several hosts in the sidebar and a conversation with tool calls, subagents and approvals"
      width="2100"
      height="1225"
    />
  </div>
</template>

<style scoped>
.home-shot {
  max-width: 1152px;
  margin: 0 auto;
  padding: 0 24px;
}
@media (min-width: 640px) {
  .home-shot { padding: 0 48px; }
}
@media (min-width: 960px) {
  .home-shot { padding: 0 64px; }
}
.home-shot img {
  display: block;
  width: 100%;
  height: auto;
}
</style>

import { h } from 'vue'
import DefaultTheme from 'vitepress/theme'
import HomeShot from './HomeShot.vue'
import Landing from './Landing.vue'
import './custom.css'

export default {
  extends: DefaultTheme,
  // The Home is the hero of index.md, then the pictures of the app, then the landing.
  Layout: () => h(DefaultTheme.Layout, null, { 'home-hero-after': () => [h(HomeShot), h(Landing)] }),
}

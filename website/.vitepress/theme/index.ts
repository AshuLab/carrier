import { h } from 'vue'
import DefaultTheme from 'vitepress/theme'
import HomeShot from './HomeShot.vue'
import './custom.css'

export default {
  extends: DefaultTheme,
  // The picture of the app under the hero of the Home.
  Layout: () => h(DefaultTheme.Layout, null, { 'home-hero-after': () => h(HomeShot) }),
}

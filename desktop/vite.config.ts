import { defineConfig, type UserConfig } from 'vite';

// Each part as one file: Electron runs JavaScript, and what comes from the rest of the repository is not in this package.
const part = (name: string, entry: string, format: 'es' | 'cjs'): UserConfig => ({
  build: { ssr: entry, target: 'node24', emptyOutDir: false, rolldownOptions: { external: ['electron'], output: { format, entryFileNames: name } } },
  ssr: { noExternal: true },
});
// what runs beside the page is in the sandbox, which takes no ES module
export default defineConfig(({ mode }) => (mode === 'preload' ? part('preload.cjs', 'src/bridge/preload.ts', 'cjs') : part('main.js', 'src/main.ts', 'es')));

import { defineConfig } from 'vite';

// The main process as one file: Electron runs JavaScript, and what comes from Carrier's `src/` is not in this package.
export default defineConfig({
  build: { ssr: 'src/main.ts', target: 'node24', rolldownOptions: { external: ['electron'], output: { entryFileNames: 'main.js' } } },
});

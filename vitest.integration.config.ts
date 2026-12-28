import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: { include: ['src/**/*.integration.test.ts', 'desktop/test/**/*.integration.test.ts'], fileParallelism: process.env.CARRIER_IT_DESKTOP !== '1' }, // two new apps at once choose the same port
});

import { defineConfig } from '@playwright/test';
export default defineConfig({
  testDir: './tests',
  timeout: 60000,
  use: { baseURL: 'http://127.0.0.1:18765', headless: true },
  webServer: {
    command: 'python3 tests/create_fixture.py && node tests/server.mjs',
    url: 'http://127.0.0.1:18765',
    reuseExistingServer: false,
  },
});

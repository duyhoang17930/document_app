import { defineConfig } from '@playwright/test';
const port = Number(process.env.WORD_EDITOR_TEST_PORT || 18765);
export default defineConfig({
  testDir: './tests',
  timeout: 60000,
  use: { baseURL: `http://127.0.0.1:${port}`, headless: true },
  webServer: {
    command: 'python3 tests/create_fixture.py && node tests/server.mjs',
    url: `http://127.0.0.1:${port}`,
    reuseExistingServer: false,
  },
});

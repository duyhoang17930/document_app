import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { basename, resolve } from 'node:path';

// Optional local reproduction. Never include a user's document in fixtures.
test('save an external DOCX through the Android export bridge', async ({ page }, testInfo) => {
  test.skip(!process.env.WORD_SAVE_SOURCE, 'Set WORD_SAVE_SOURCE to a local reproduction DOCX');
  test.setTimeout(180000);
  if (process.env.WORD_SAVE_BASELINE_ASSETS) {
    await page.route('**/*', route => {
      const name = basename(new URL(route.request().url()).pathname) || 'index.html';
      const path = resolve(process.env.WORD_SAVE_BASELINE_ASSETS, name);
      if (!existsSync(path) || name.endsWith('.docx')) return route.fallback();
      const contentType = name.endsWith('.js') ? 'application/javascript' : name.endsWith('.css') ? 'text/css' : undefined;
      return route.fulfill({ body: readFileSync(path), contentType });
    });
  }
  const source = testInfo.outputPath('prepared.docx');
  execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
    `--dart-define=INK_SOURCE=${resolve(process.env.WORD_SAVE_SOURCE)}`,
    `--dart-define=INK_OUTPUT=${source}`, 'tools/word_editor/tests/drawing_bridge_test.dart'],
  { cwd: resolve('../..'), timeout: 60000 });
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(source) }));
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.evaluate(() => window.wordEditor.insertText('Save regression '));
  await page.evaluate(() => window.wordEditor.exportDocument(1001));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 1001 && ['exportDone', 'exportError'].includes(m.type)));
  const messages = await page.evaluate(() => window.bridgeMessages.filter(m => m.id === 1001));
  expect(messages.find(m => m.type === 'exportError')).toBeUndefined();
  const raw = testInfo.outputPath('raw.docx');
  writeFileSync(raw, Buffer.from(messages.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64'));
  const saved = testInfo.outputPath('saved.docx');
  execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded', '--dart-define=FULL_WORD_SAVE=true',
    `--dart-define=DOCX_SOURCE=${source}`, `--dart-define=DOCX_EXPORT=${raw}`,
    `--dart-define=DOCX_RESULT=${saved}`,
    'tools/word_editor/tests/native_export_test.dart'], { cwd: resolve('../..'), timeout: 60000 });
  await page.unroute('**/document.docx');
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(saved) }));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await expect(page.locator('#editor')).toContainText('Save regression');
  await page.evaluate(() => window.wordEditor.exportDocument(1002));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 1002 && ['exportDone', 'exportError'].includes(m.type)));
  const second = await page.evaluate(() => window.bridgeMessages.filter(m => m.id === 1002));
  expect(second.find(m => m.type === 'exportError')).toBeUndefined();
  const secondRaw = testInfo.outputPath('second-raw.docx');
  writeFileSync(secondRaw, Buffer.from(second.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64'));
  execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded', '--dart-define=FULL_WORD_SAVE=true',
    `--dart-define=DOCX_SOURCE=${saved}`, `--dart-define=DOCX_EXPORT=${secondRaw}`,
    `--dart-define=DOCX_RESULT=${testInfo.outputPath('saved-again.docx')}`,
    'tools/word_editor/tests/native_export_test.dart'], { cwd: resolve('../..'), timeout: 60000 });
});

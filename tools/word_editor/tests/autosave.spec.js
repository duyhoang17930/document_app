import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

test.use({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true });

test('export preserves focus and accepts typing; each revision reopens through the native bridge', async ({ page }, testInfo) => {
  test.setTimeout(120000);
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last().tap();
  await page.keyboard.type('BeforeDraft ');
  const before = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1).revision);
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const converter = primary.converter;
    const original = converter.exportToDocx.bind(converter);
    converter.exportToDocx = async (...args) => {
      // exportDocx already prepared immutable document JSON, but has not yet
      // serialized it or compressed the ZIP. Edit while this step is pending.
      window.snapshotReady = true;
      await new Promise(resolve => { window.releaseExport = resolve; });
      return original(...args);
    };
    window.focusBeforeExport = document.activeElement;
    void window.wordEditor.exportDocument(701);
  });
  await page.waitForFunction(() => window.snapshotReady);
  expect(await page.evaluate(() => document.activeElement === window.focusBeforeExport)).toBe(true);
  await page.keyboard.type('AfterDraft ');
  await expect(page.locator('#editor')).toContainText('AfterDraft');
  const after = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1).revision);
  expect(after).toBeGreaterThan(before);
  await page.evaluate(() => window.releaseExport());
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 701));
  expect(await page.evaluate(() => window.bridgeMessages.find(m => m.type === 'exportDone' && m.id === 701).revision)).toBe(before);
  // Export the newer revision after the first immutable snapshot completes.
  await page.evaluate(() => {
    window.snapshotReady = false;
    void window.wordEditor.exportDocument(702);
  });
  await page.waitForFunction(() => window.snapshotReady);
  await page.evaluate(() => window.releaseExport());
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 702));
  const exports = await page.evaluate(() => Object.fromEntries([701, 702].map(id => [id,
    window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === id).map(m => m.content)])));
  for (const id of [701, 702]) {
    const chunks = exports[id];
    const raw = testInfo.outputPath(`raw-${id}.docx`), saved = testInfo.outputPath(`saved-${id}.docx`);
    writeFileSync(raw, Buffer.from(chunks.join(''), 'base64'));
    execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
      `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`, `--dart-define=DOCX_EXPORT=${raw}`,
      `--dart-define=DOCX_RESULT=${saved}`, 'tools/word_editor/tests/native_export_test.dart'], { cwd: resolve('../..'), timeout: 60000 });
    await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(saved) }));
    await page.reload();
    await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
    await expect(page.locator('#editor')).toContainText('BeforeDraft');
    if (id === 701) await expect(page.locator('#editor')).not.toContainText('AfterDraft');
    else await expect(page.locator('#editor')).toContainText('AfterDraft');
    await page.unroute('**/document.docx');
  }
});

test('export waits for IME composition without blur and reports bounded performance data', async ({ page }, testInfo) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last().tap();
  await page.evaluate(() => {
    document.activeElement.dispatchEvent(new CompositionEvent('compositionstart', { bubbles: true, data: 'tiếng' }));
    window.focusBeforeExport = document.activeElement;
    void window.wordEditor.exportDocument(703);
  });
  await page.waitForTimeout(250);
  expect(await page.evaluate(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 703))).toBe(false);
  expect(await page.evaluate(() => document.activeElement === window.focusBeforeExport)).toBe(true);
  await page.evaluate(() => document.activeElement.dispatchEvent(new CompositionEvent('compositionend', { bubbles: true, data: 'tiếng' })));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportMetrics' && m.id === 703));
  const metrics = await page.evaluate(() => window.bridgeMessages.find(m => m.type === 'exportMetrics' && m.id === 703));
  writeFileSync(testInfo.outputPath('export-metrics.json'), JSON.stringify(metrics));
  expect(metrics.jsExportMs).toBeGreaterThan(0);
  expect(metrics.totalMs).toBeGreaterThan(metrics.jsExportMs);
  await testInfo.attach('export-metrics', { body: JSON.stringify(metrics), contentType: 'application/json' });
});

test('selection, scroll and zoom do not report document mutations', async ({ page }) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.waitForTimeout(200);
  const before = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').length);
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.commands.setTextSelection({ from: 2, to: 5 });
    primary.presentationEditor.setZoom(0.65);
    window.scrollBy(0, 100);
  });
  await page.waitForTimeout(200);
  expect(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').length)).toBe(before);
});

import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

test.use({ viewport: { width: 390, height: 700 }, isMobile: true, hasTouch: true });

test('rail width changes preserve real content, page and numbered previews', async ({ page }, info) => {
  const fixture = info.outputPath('eight-pages.docx');
  execFileSync('python3', ['tests/long-save-fixture.py', '8', 'rich', fixture]);
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(fixture) }));
  await page.addInitScript(() => {
    window.messages = [];
    window.WordBridge = { postMessage: message => window.messages.push(JSON.parse(message)) };
  });
  await page.goto('/');
  await page.waitForFunction(() => window.messages.some(m => m.type === 'ready'));
  await page.evaluate(() => {
    window.originalEditor = window.wordEditor.editor;
    window.originalDoc = window.wordEditor.editor.activeEditor.state.doc;
    return window.wordEditor.goToPage(10, 6);
  });
  for (const [id, width] of [[11, 330], [12, 390], [13, 330]]) {
    await page.setViewportSize({ width, height: 700 });
    await page.evaluate(async ({ id }) => {
      window.dispatchEvent(new ErrorEvent('error', {
        message: 'ResizeObserver loop completed with undelivered notifications.',
        cancelable: true,
      }));
      await window.wordEditor.restorePageAfterResize(id, 6);
      window.wordEditor.pageInfo(id);
    }, { id });
    await expect.poll(() => page.evaluate(id => window.messages
      .filter(m => m.type === 'pageInfo' && m.id === id).at(-1)?.currentPage, id)).toBe(6);
    expect(await page.evaluate(() => window.wordEditor.editor === window.originalEditor &&
      window.wordEditor.editor.activeEditor.state.doc === window.originalDoc)).toBe(true);
    expect(await page.evaluate(() => window.messages.filter(m => m.type === 'error'))).toEqual([]);
    expect(await page.locator('#status').isHidden()).toBe(true);
    const previews = await page.evaluate(() => window.messages.filter(m => m.type === 'pagePreviews').at(-1));
    expect(previews.pageCount).toBe(8);
    expect(previews.pages.find(p => p.page === 6)?.text).toContain('PAGE-006');
  }
  // Scrolling the main document reports the active page without a navigation request.
  await page.evaluate(() => {
    scrollTo({ top: 0, behavior: 'instant' });
    window.dispatchEvent(new Event('scroll'));
  });
  await expect.poll(() => page.evaluate(() => window.messages
    .filter(m => m.type === 'pageInfo' && m.id === 0).at(-1)?.currentPage)).toBe(1);
  await page.evaluate(() => window.dispatchEvent(new ErrorEvent('error', {
    message: 'Actual unexpected editor failure', cancelable: true,
  })));
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'error').at(-1)?.message))
    .toBe('Actual unexpected editor failure');
});

import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

test.use({ viewport: { width: 390, height: 500 }, isMobile: true, hasTouch: true });

test('ink stays on document page one across repeated virtualized scrolling', async ({ page }, info) => {
  const fixture = info.outputPath('twelve-pages.docx');
  execFileSync('python3', ['tests/long-save-fixture.py', '12', 'rich', fixture]);
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(fixture) }));
  await page.addInitScript(() => {
    window.messages = [];
    window.WordBridge = { postMessage: m => window.messages.push(JSON.parse(m)) };
  });
  await page.goto('/');
  await page.waitForFunction(() => window.messages.some(m => m.type === 'drawingLayout' && m.anchors.some(a => a.id === '00000001')));
  await page.evaluate(() => window.wordEditor.setDrawingInk({ strokes: [{
    id: 'page-one-line', paragraph: '00000001', position: 0,
    color: 4294901760, width: 3, points: [[10, 15], [70, 15]],
  }] }));
  const path = page.locator('#editor [data-page-number="1"] svg[data-document-ink] path');
  await expect(path).toHaveCount(1);
  const original = await path.getAttribute('d');
  for (const target of [6, 1, 9, 1]) {
    await page.evaluate(target => window.wordEditor.goToPage(target, target), target);
    const paintedPages = await page.evaluate(() => [...document.querySelectorAll('#editor [data-page-number]')]
      .filter(p => p.querySelector('svg[data-document-ink] path'))
      .map(p => Number(p.dataset.pageNumber)));
    expect(paintedPages.every(p => p === 1)).toBe(true);
    if (target === 1) {
      await expect(path).toHaveCount(1);
      expect(await path.getAttribute('d')).toBe(original);
    }
    const wrongAnchors = await page.evaluate(() => {
      const anchors = window.messages.filter(m => m.type === 'drawingLayout').at(-1).anchors;
      const pages = [...document.querySelectorAll('#editor [data-page-number]')];
      return anchors.filter(a => {
        const p = pages.find(p => Math.abs(p.getBoundingClientRect().top - a.pageBounds.top) < 1);
        return p && a.page !== Number(p.dataset.pageNumber) - 1;
      }).length;
    });
    expect(wrongAnchors).toBe(0);
  }
});

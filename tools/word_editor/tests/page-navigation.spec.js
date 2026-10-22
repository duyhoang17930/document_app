import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';

function eightPages() {
  return execFileSync('python3', ['-c', `
from zipfile import ZipFile
from io import BytesIO
with ZipFile('tests/fixture.docx') as z:
 parts={n:z.read(n) for n in z.namelist()}
s=parts['word/document.xml'].decode()
a=s.index('<w:body>')+len('<w:body>'); b=s.index('<w:sectPr')
pages=''.join('<w:p>'+('<w:pPr><w:pageBreakBefore/></w:pPr>' if i>1 else '')+f'<w:r><w:t>Scroll page {i}</w:t></w:r></w:p>' for i in range(1,9))
parts['word/document.xml']=(s[:a]+pages+s[b:]).encode()
out=BytesIO()
with ZipFile(out,'w') as z:
 for n,v in parts.items(): z.writestr(n,v)
import sys
sys.stdout.buffer.write(out.getvalue())
`]);
}

test.use({ viewport: { width: 390, height: 500 }, hasTouch: true, isMobile: true });

for (const { target, nested } of [
  { target: 5, nested: false },
  { target: 8, nested: false },
  { target: 5, nested: true },
]) {
  test(`jump to page ${target} then pan back (${nested ? 'nested' : 'window'} scroller)`, async ({ page }) => {
    await page.route('**/document.docx', route => route.fulfill({ body: eightPages() }));
    await page.addInitScript(() => {
      window.bridgeMessages = [];
      window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
    });
    await page.goto('/?mode=editing');
    await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
    if (nested) {
      await page.evaluate(() => {
        const root = document.getElementById('editor');
        root.style.height = '100vh';
        root.style.overflowY = 'auto';
      });
    }
    const original = await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.toJSON());
    await page.evaluate(target => window.wordEditor.goToPage(50, target), target);
    await page.waitForTimeout(300);
    await expect(page.locator(`[data-page-number="${target}"]`)).toBeInViewport();
    const clipped = await page.evaluate(() => [...document.querySelectorAll('#editor *')]
      .filter(n => getComputedStyle(n).overflowY === 'hidden' && n.scrollTop > 1)
      .map(n => ({ className: n.className, top: n.scrollTop })));
    expect(clipped, 'navigation must not scroll non-pannable clipping ancestors').toEqual([]);
    const client = await page.context().newCDPSession(page);
    for (let number = target - 1; number >= 1; number--) {
      for (let swipe = 0; swipe < 4; swipe++) {
        await client.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 190, y: 120 }] });
        for (let y = 140; y <= 440; y += 30) {
          await client.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: 190, y }] });
          await page.waitForTimeout(16);
        }
        await client.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
        await page.waitForTimeout(150);
        const visible = await page.locator(`[data-page-number="${number}"]`).evaluateAll(nodes => nodes.some(n => {
          const r = n.getBoundingClientRect(); return r.top < innerHeight && r.bottom > 0;
        }));
        if (visible) break;
      }
      await expect.poll(() => page.locator(`[data-page-number="${number}"]`).evaluateAll(nodes => nodes.some(n => {
        const r = n.getBoundingClientRect(); return r.top < innerHeight && r.bottom > 0;
      }))).toBe(true);
    }
    expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.toJSON())).toEqual(original);
  });
}

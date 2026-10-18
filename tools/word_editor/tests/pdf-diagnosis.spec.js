import { test, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';

test('diagnose an explicitly supplied private copy without logging content', async ({ page }) => {
  test.setTimeout(100000);
  const root = process.env.WORD_PDF_DIAGNOSTIC;
  test.skip(!root, 'An explicitly authorized diagnostic copy is required');
  await page.route('**/document.docx', r => r.fulfill({ body: readFileSync(`${root}/render.docx`) }));
  await page.route('**/ink.json', r => r.fulfill({ body: readFileSync(`${root}/ink.json`), contentType: 'application/json' }));
  await page.goto('/pdf.html');
  await page.waitForFunction(() => window.pdfDimensions || window.pdfFailure, null, { timeout: 75000 });
  expect(await page.evaluate(() => window.pdfFailure)).toBeUndefined();
  const dims = await page.evaluate(() => window.pdfDimensions);
  expect(dims.length).toBeGreaterThan(0);
  console.log('Diagnostic layout page count:', dims.length);
  const ink = JSON.parse(readFileSync(`${root}/ink.json`, 'utf8'));
  let painted = 0;
  for (let i = 0; i < dims.length; i++) {
    await page.evaluate(i => window.wordPdf.page(i), i);
    expect(await page.evaluate(() => window.pdfFailure)).toBeUndefined();
    painted += await page.locator('#word-print-root svg[data-document-ink] path, #word-print-root svg[data-document-ink] circle').count();
    await page.pdf({ path: `${root}/page-${i + 1}.pdf`, width: `${dims[i].width / 96}in`, height: `${dims[i].height / 96}in`,
      printBackground: true, margin: { top: 0, bottom: 0, left: 0, right: 0 } });
  }
  console.log('Diagnostic painted strokes:', painted);
  expect(painted).toBe(ink.strokes.length);
});

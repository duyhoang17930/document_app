import { test, expect } from '@playwright/test';

test('offline document opens with image, table, pages and exports DOCX', async ({ page }) => {
  const errors = [];
  page.on('pageerror', error => errors.push(error.message));
  const externalRequests = [];
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.hostname !== '127.0.0.1') {
      externalRequests.push(url.href);
      return route.abort();
    }
    return route.continue();
  });
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(message => message.type === 'ready'));
  await expect(page.locator('#editor')).toContainText('Quarterly report');
  await expect(page.locator('#editor')).toContainText('Product');
  await expect(page.locator('#editor')).toContainText('Second page content');
  await expect(page.locator('#editor img')).toHaveCount(1);
  await expect(page.locator('[data-page-number]')).toHaveCount(2);
  await page.evaluate(async () => window.wordEditor.exportDocument(1));
  await page.waitForFunction(() => window.bridgeMessages.some(message => message.type === 'exportDone'));
  expect(errors).toEqual([]);
  expect(externalRequests).toEqual([]);
});

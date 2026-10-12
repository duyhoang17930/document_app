import { test, expect } from '@playwright/test';

test.use({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true });

async function open(page) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/');
  await page.waitForFunction(() => window.bridgeMessages.some(message => message.type === 'ready'));
}

test('tap a lower page preserves viewport', async ({ page }) => {
  await open(page);
  const second = page.locator('[data-page-number]').nth(1);
  await second.scrollIntoViewIfNeeded();
  const text = second.getByText('Second page content', { exact: true }).last();
  await text.scrollIntoViewIfNeeded();
  const before = await page.evaluate(() => window.scrollY);
  const box = await text.boundingBox();
  await page.touchscreen.tap(box.x + box.width / 2, box.y + box.height / 2);
  await page.waitForTimeout(400);
  const after = await page.evaluate(() => window.scrollY);
  expect(Math.abs(after - before)).toBeLessThan(5);
});

test('soft-keyboard Enter creates a paragraph', async ({ page }) => {
  await open(page);
  const text = page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last();
  await text.tap();
  const before = await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.toJSON());
  await page.evaluate(() => {
    document.activeElement.dispatchEvent(new InputEvent('beforeinput', {
      inputType: 'insertParagraph', bubbles: true, cancelable: true, isComposing: false,
    }));
  });
  const after = await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.toJSON());
  const count = doc => JSON.stringify(doc).split('"type":"paragraph"').length;
  expect(count(after)).toBe(count(before) + 1);
});

test('physical Enter creates only one paragraph', async ({ page }) => {
  await open(page);
  await page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last().tap();
  const count = () => page.evaluate(() => JSON.stringify(window.wordEditor.editor.activeEditor.state.doc.toJSON()).split('"type":"paragraph"').length);
  const before = await count();
  await page.keyboard.press('Enter');
  expect(await count()).toBe(before + 1);
});

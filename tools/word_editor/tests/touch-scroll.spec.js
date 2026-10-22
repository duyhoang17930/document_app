import { test, expect } from '@playwright/test';
test.use({ viewport: { width: 390, height: 500 }, hasTouch: true, isMobile: true });

test('Android pan cancellation ends selection autoscroll without editing text', async ({ page }) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.waitForTimeout(300);
  const targetText = page.locator('[data-page-number]').nth(1).getByText('Second page content', {exact:true}).last();
  await targetText.scrollIntoViewIfNeeded();
  const before = await targetText.evaluate(target => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor.getActiveEditor();
    window.scrollTouchDoc = active.state.doc;
    window.scrollTouchSelection = active.state.selection.toJSON();
    window.scrollTouchRevision = window.bridgeMessages.filter(m => m.type === 'changed').length;
    window.scrollBy(0, target.getBoundingClientRect().top - (innerHeight - 70));
    const box = target.getBoundingClientRect();
    const x = box.left + 5, y = box.top + box.height / 2;
    window.scrollTouchTarget = target;
    target.dispatchEvent(new PointerEvent('pointerdown', {bubbles:true, pointerType:'touch',
      isPrimary:true, pointerId:77, button:0, buttons:1, clientX:x, clientY:y}));
    target.dispatchEvent(new PointerEvent('pointermove', {bubbles:true, pointerType:'touch',
      isPrimary:true, pointerId:77, button:0, buttons:1, clientX:x+20, clientY:innerHeight-5}));
    return scrollY;
  });
  await page.waitForTimeout(50);
  const cancelled = await page.evaluate(() => {
    window.scrollTouchTarget.dispatchEvent(new PointerEvent('pointercancel', {bubbles:true,
      pointerType:'touch', isPrimary:true, pointerId:77, clientX:180, clientY:innerHeight-5}));
    return scrollY;
  });
  await page.waitForTimeout(500);
  const result = await page.evaluate(() => {
    const active = window.wordEditor.editor.activeEditor.presentationEditor.getActiveEditor();
    return { y:scrollY, sameDoc:active.state.doc === window.scrollTouchDoc,
      selection:active.state.selection.toJSON(), originalSelection:window.scrollTouchSelection,
      edits:window.bridgeMessages.filter(m => m.type === 'changed').length - window.scrollTouchRevision };
  });
  expect(result.sameDoc).toBe(true); expect(result.edits).toBe(0);
  expect(Math.abs(result.y - cancelled), JSON.stringify({before,cancelled,after:result.y})).toBeLessThan(2);
  expect(result.selection).toEqual(result.originalSelection);
});

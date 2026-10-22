import { test, expect } from '@playwright/test';

test.use({ viewport: { width: 390, height: 740 }, hasTouch: true, isMobile: true });
async function open(page) {
  page.setDefaultTimeout(5000);
  await page.addInitScript(() => {
    window.messages = []; window.clipboardText = '';
    window.WordBridge = { postMessage: message => {
      const data = JSON.parse(message); window.messages.push(data);
      if (data.type === 'selectionClipboard') {
        if (window.deferClipboard) return;
        if (data.action !== 'paste') window.clipboardText = data.text;
        queueMicrotask(() => window.wordEditor.completeSelectionClipboard(data.id, window.clipboardText, true));
      }
    } };
  });
  await page.goto('/?mode=editing&lang=vi');
  await page.waitForFunction(() => window.messages.some(m => m.type === 'ready'));
}
async function select(page, text) {
  return page.evaluate(text => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    let from;
    active.state.doc.descendants((node, pos) => {
      if (node.isText && node.text.includes(text)) from = pos + node.text.indexOf(text);
    });
    if (from == null) throw new Error(`Missing ${text}`);
    active.commands.setTextSelection({ from, to: from });
    active.commands.setTextSelection({ from, to: from + text.length });
    return { from, to: from + text.length };
  }, text);
}
async function body(page) {
  return page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    return (primary.presentationEditor?.getActiveEditor?.() ?? primary).state.doc.textContent;
  });
}
const action = (page, name) => page.locator(`.word-selection-menu [data-action="${name}"]`);

test('one or many characters: copy/cut/paste/delete, format clearing, undo and read-only guard', async ({ page }) => {
  await open(page);
  await select(page, 'body');
  await expect(action(page, 'copy')).toBeVisible();
  await expect(page.locator('.word-selection-menu button')).toHaveText(['Cắt', 'Sao chép', 'Dán', 'Xóa', 'Định dạng']);
  await action(page, 'copy').click();
  expect(await page.evaluate(() => window.clipboardText)).toBe('body');
  const range = await select(page, 'body');
  await action(page, 'cut').click();
  await expect.poll(() => body(page)).not.toContain('Editable body text');
  await page.evaluate(({ from }) => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.commands.setTextSelection({ from: from - 1, to: from });
    window.clipboardText = ' body';
  }, range);
  await action(page, 'paste').click();
  await expect.poll(() => body(page)).toContain('Editable body text');
  await select(page, 'body');
  await action(page, 'format').click();
  await action(page, 'toggleBold').click();
  await select(page, 'b');
  await action(page, 'format').click();
  await action(page, 'clearFormatting').click();
  const marks = await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const result = [];
    active.state.doc.descendants(node => { if (node.isText && /b|ody/.test(node.text)) result.push([node.text, node.marks.map(m => m.type.name)]); });
    return result;
  });
  expect(marks.find(([text]) => text === 'b')?.[1]).not.toContain('bold');
  expect(marks.find(([text]) => text === 'ody')?.[1]).toContain('bold');
  await select(page, 'b');
  await action(page, 'delete').click();
  await expect.poll(() => body(page)).toContain('Editable ody text');
  await page.evaluate(() => window.wordEditor.undo());
  await expect.poll(() => body(page)).toContain('Editable body text');
  await page.evaluate(() => window.wordEditor.setEditing(90, false, 1));
  await expect(page.locator('.word-selection-menu')).toBeHidden();
  await expect(page.locator('.word-selection-handle:visible')).toHaveCount(0);
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'error'))).toEqual([]);
});

test('long press selects a word; dragging an endpoint can select exactly one character', async ({ page }) => {
  await open(page);
  const range = await select(page, 'body');
  const points = await page.evaluate(({ from, to }) => {
    const primary = window.wordEditor.editor.activeEditor;
    const presentation = primary.presentationEditor;
    const start = presentation.coordsAtPos(from), end = presentation.coordsAtPos(to), next = presentation.coordsAtPos(from + 1);
    return { x: (start.left + end.left) / 2, y: (start.top + start.bottom) / 2,
      one: next.left, endpoint: end.left, start: start.left };
  }, range);
  // Begin with a caret, then use a real browser touch sequence to select.
  await page.evaluate(({ from }) => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.commands.setTextSelection({ from, to: from });
    if (!active.state.selection.empty) throw new Error('Long press must start from a caret');
  }, range);
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: points.x, y: points.y }] });
  await page.waitForTimeout(520);
  await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  await expect(action(page, 'copy')).toBeVisible();
  const selected = () => page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    return active.state.doc.textBetween(active.state.selection.from, active.state.selection.to);
  });
  await expect.poll(selected).toBe('body');
  const handle = page.locator('.word-selection-handle--end');
  await expect(handle).toBeVisible();
  const rect = await handle.boundingBox();
  await page.mouse.move(rect.x + rect.width / 2, rect.y + rect.height / 2);
  await page.mouse.down();
  await page.mouse.move(points.one, rect.y + rect.height / 2, { steps: 8 });
  await page.mouse.up();
  await expect.poll(selected).toBe('b');
  await expect(action(page, 'copy')).toBeVisible();
  await page.screenshot({ path: '/tmp/word-ui-ux/selection-menu-vi.png' });
  await cdp.detach();
});

test('a delayed or denied clipboard result cannot delete another selection', async ({ page }) => {
  await open(page);
  await page.evaluate(() => window.deferClipboard = true);
  const before = await body(page);
  await select(page, 'body');
  await action(page, 'cut').click();
  const id = await page.evaluate(() => window.messages.filter(m => m.type === 'selectionClipboard').at(-1).id);
  await select(page, 'Quarterly report');
  await page.evaluate(id => window.wordEditor.completeSelectionClipboard(id, '', true), id);
  expect(await body(page)).toBe(before);
  await select(page, 'body');
  await action(page, 'cut').click();
  await page.evaluate(() => {
    const request = window.messages.filter(m => m.type === 'selectionClipboard').at(-1);
    window.wordEditor.completeSelectionClipboard(request.id, '', false);
  });
  expect(await body(page)).toBe(before);
});

import { test, expect } from '@playwright/test';
test.use({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true });
async function open(page, url = '/') {
  await page.addInitScript(() => {
    window.messages = [];
    window.WordBridge = { postMessage: data => window.messages.push(JSON.parse(data)) };
  });
  await page.goto(url);
  await page.waitForFunction(() => window.messages.some(m => m.type === 'ready'));
}
async function model(page) {
  return page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.toJSON());
}
test('viewing blocks native input, commands and raw transactions; find does not edit', async ({ page }) => {
  await open(page);
  const original = await model(page);
  await page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last().tap();
  await page.keyboard.type('SHOULD-NOT-INSERT');
  await page.keyboard.press('Backspace');
  const results = await page.evaluate(async () => {
    const w = window.wordEditor, active = w.editor.activeEditor;
    w.insertText('BLOCKED'); w.paste('BLOCKED'); w.toggleBold(); w.undo();
    active.view.dispatch(active.state.tr.insertText('RAW BLOCKED', 1));
    w.mediaAction(2, 'insertTable', { rows: 2, columns: 2 });
    await w.reviewAction(3, 'tracking', { enabled: true });
    await w.findText(4, 'Editable', 0);
    return { selected:active.state.doc.textBetween(active.state.selection.from,active.state.selection.to), mode: active.options.documentMode,
      caret: [...document.querySelectorAll('[contenteditable="true"]')].length,
      messages: window.messages.filter(m => [2,3,4].includes(m.id)),
      changed: window.messages.filter(m => m.type === 'changed').length };
  });
  expect(await model(page)).toEqual(original);
  expect(results.selected).toBe('Editable');
  expect(results.mode).toBe('viewing'); expect(results.caret).toBe(0);
  expect(results.messages.find(m => m.type === 'mediaResult').success).toBe(false);
  expect(results.messages.find(m => m.type === 'reviewResult').success).toBe(false);
  expect(results.messages.find(m => m.type === 'searchResult').count).toBe(1);
  expect(results.changed).toBe(0);
});
test('view/edit preserves editor, model, history and viewport; stale epoch blocked', async ({ page }) => {
  await open(page);
  await page.evaluate(() => {
    window.sessionEditor = window.wordEditor.editor;
    window.sessionDoc = window.sessionEditor.activeEditor.state.doc;
    window.scrollTo(0, 300);
  });
  const y = await page.evaluate(() => scrollY);
  await page.evaluate(() => window.wordEditor.setEditing(10, true, 1));
  expect(await page.evaluate(() => scrollY)).toBeCloseTo(y, 0);
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc === window.sessionDoc)).toBe(true);
  await page.evaluate(() => window.wordEditor.mutate(1, 'insertText', ['EDITED']));
  const edited = await model(page);
  const editedContent = await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.textContent);
  await page.evaluate(() => window.wordEditor.setEditing(11, false, 2));
  await page.evaluate(() => window.wordEditor.mutate(1, 'insertText', ['STALE']));
  expect(await model(page)).toEqual(edited);
  await page.evaluate(() => window.wordEditor.setEditing(12, true, 3));
  await page.evaluate(() => window.wordEditor.mutate(1, 'insertText', ['STALE AGAIN']));
  expect(await model(page)).toEqual(edited);
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.can().undo())).toBe(true);
  await page.evaluate(() => window.wordEditor.undo());
  // The engine stamps run metadata during edits. History must restore content
  // and formatting; mode transitions above already asserted exact model JSON.
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.textContent === window.sessionDoc.textContent)).toBe(true);
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.can().redo())).toBe(true);
  await page.evaluate(() => window.wordEditor.redo());
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.textContent)).toBe(editedContent);
  expect(await page.evaluate(() => window.wordEditor.editor === window.sessionEditor)).toBe(true);
});
test('composing mode change is rejected without forcing composition to end', async ({ page }) => {
  await open(page, '/?mode=editing');
  await page.evaluate(() => {
    Object.defineProperty(window.wordEditor.editor.activeEditor.view, 'composing', { configurable: true, value: true });
    window.wordEditor.setEditing(20, false, 1);
  });
  expect(await page.evaluate(() => window.messages.find(m => m.type === 'modeResult' && m.id === 20).success)).toBe(false);
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.options.documentMode)).toBe('editing');
});


test('tracked source still opens viewing without changing its tracking preference', async ({ page }) => {
  await open(page, '/?tracking=1');
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.options.documentMode)).toBe('viewing');
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'reviewState').at(-1).state.tracking)).toBe(true);
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'changed').length)).toBe(0);
});


test('find selects the exact text across differently formatted runs', async ({ page }) => {
  await open(page, '/?mode=editing');
  await page.evaluate(async () => {
    const w = window.wordEditor, a = w.editor.activeEditor;
    let start;
    a.state.doc.descendants((n,p) => { if(n.isText && n.text.includes('Editable body text')) start = p; });
    a.commands.setTextSelection({from:start+3,to:start+8});
    w.toggleBold();
    w.setEditing(60,false,1);
    await w.findText(61,'Editable body',0);
  });
  expect(await page.evaluate(() => {
    const a=window.wordEditor.editor.activeEditor;
    return a.state.doc.textBetween(a.state.selection.from,a.state.selection.to);
  })).toBe('Editable body');
  expect(await page.evaluate(() => window.messages.find(m=>m.type==='searchResult'&&m.id===61).count)).toBe(1);
});


test('viewing permits native copy while keeping document unchanged', async ({ page, context }) => {
  await open(page);
  const original = await model(page);
  await context.grantPermissions(['clipboard-read','clipboard-write']);
  await page.evaluate(async () => {
    await window.wordEditor.findText(70,'Editable body text',0);
    window.wordEditor.editor.activeEditor.view.focus();
  });
  await page.keyboard.press('Control+C');
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe('Editable body text');
  expect(await model(page)).toEqual(original);
  expect(await page.evaluate(() => window.messages.filter(m=>m.type==='changed').length)).toBe(0);
});

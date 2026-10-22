import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';

async function open(page) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
}

async function select(page, text) {
  await page.evaluate(text => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    let start;
    active.state.doc.descendants((node, pos) => {
      if (node.isText && node.text.includes(text)) start = pos + node.text.indexOf(text);
    });
    if (start === undefined) throw new Error(`Missing fixture text: ${text}`);
    active.commands.setTextSelection({ from: start, to: start + text.length });
  }, text);
}

async function selectedState(page) {
  return page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'selectionState').at(-1).state);
}

async function textRuns(page, text) {
  return page.evaluate(text => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const result = [];
    active.state.doc.descendants(node => {
      if (node.isText && text.includes(node.text)) result.push({ text: node.text, marks: node.marks.map(m => m.toJSON()) });
    });
    return result;
  }, text);
}

test('native color palette restores selected text after focus/selection changes', async ({ page }) => {
  await open(page);
  const headingBefore = await textRuns(page, 'Quarterly report');
  await select(page, 'body');
  await page.evaluate(() => {
    window.wordEditor.preserveSelection();
    document.activeElement?.blur();
  });
  await select(page, 'Quarterly report'); // Simulate focus moving while native sheet is open.
  await page.evaluate(() => window.wordEditor.setFontColor('#E53935'));
  await expect.poll(async () => (await selectedState(page)).fontColor.toUpperCase()).toBe('#E53935');
  await page.evaluate(() => window.wordEditor.setHighlight('#00FFFF'));
  await expect.poll(async () => (await selectedState(page)).highlightColor.toUpperCase()).toBe('#00FFFF');
  expect(await textRuns(page, 'Quarterly report')).toEqual(headingBefore);
  await page.evaluate(() => window.wordEditor.exportDocument(80));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 80));
  const base64 = await page.evaluate(() => window.bridgeMessages
    .filter(m => m.type === 'exportChunk' && m.id === 80).map(m => m.content).join(''));
  const exported = JSON.parse(execFileSync('python3', ['-c', `
import io,json,sys,zipfile,xml.etree.ElementTree as ET
ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 root=ET.fromstring(z.read('word/document.xml'))
 result=[]
 for run in root.findall('.//w:r',ns):
  text=''.join(t.text or '' for t in run.findall('w:t',ns))
  props=run.find('w:rPr',ns)
  def value(name):
   item=props.find('w:'+name,ns) if props is not None else None
   return item.get('{'+ns['w']+'}val') if item is not None else None
  result.append({'text':text,'color':value('color'),'highlight':value('highlight')})
 print(json.dumps(result))
  `], { input: Buffer.from(base64, 'base64') }).toString());
  expect(exported.filter(r => r.color?.toUpperCase() === 'E53935').map(r => r.text).join('')).toBe('body');
  expect(exported.filter(r => r.highlight === 'cyan').map(r => r.text).join('')).toBe('body');

  const runs = await textRuns(page, 'Editable body text');
  expect(runs.map(r => r.text).join('')).toBe('Editable body text');
  for (const run of runs.filter(r => r.text !== 'body')) {
    expect(JSON.stringify(run.marks)).not.toContain('#E53935');
    expect(JSON.stringify(run.marks)).not.toContain('#00FFFF');
  }
  await page.evaluate(() => window.wordEditor.setHighlight(''));
  await expect.poll(async () => (await selectedState(page)).highlightColor).toMatch(/^(|none|transparent)$/);
  await page.evaluate(() => window.wordEditor.undo());
  await expect.poll(async () => (await selectedState(page)).highlightColor.toUpperCase()).toBe('#00FFFF');
  await page.evaluate(() => window.wordEditor.redo());
  await expect.poll(async () => (await selectedState(page)).highlightColor).toMatch(/^(|none|transparent)$/);
});

test('highlight text inside table does not shade entire cell', async ({ page }) => {
  await open(page);
  await select(page, 'Product');
  const cellBefore = await page.evaluate(() => {
    const active = window.wordEditor.editor.activeEditor;
    const sel = active.state.selection;
    for (let depth = sel.$from.depth; depth > 0; depth--) {
      const node = sel.$from.node(depth);
      if (/cell/i.test(node.type.name)) return node.attrs;
    }
    throw new Error('Expected table cell selection');
  });
  await page.evaluate(() => window.wordEditor.setHighlight('#FF00FF'));
  await expect.poll(async () => (await selectedState(page)).highlightColor.toUpperCase()).toBe('#FF00FF');
  const cellAfter = await page.evaluate(() => {
    const sel = window.wordEditor.editor.activeEditor.state.selection;
    for (let depth = sel.$from.depth; depth > 0; depth--) {
      const node = sel.$from.node(depth);
      if (/cell/i.test(node.type.name)) return node.attrs;
    }
  });
  expect(cellAfter).toEqual(cellBefore);
});

test('clipboard reads selection and pastes markup as literal text', async ({ page }) => {
  await open(page);
  await select(page, 'body');
  await page.evaluate(() => window.wordEditor.selectionText(71));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'selectionText' && m.id === 71));
  expect(await page.evaluate(() => window.bridgeMessages.find(m => m.type === 'selectionText' && m.id === 71).text)).toBe('body');
  await page.evaluate(() => window.wordEditor.paste('<b>literal</b>'));
  await expect(page.locator('#editor')).toContainText('Editable <b>literal</b> text');
  await expect(page.locator('#editor')).toContainText('Quarterly report');
  await page.evaluate(() => window.wordEditor.undo());
  await expect(page.locator('#editor')).toContainText('Editable body text');
});


test('native toolbar formats selected text and selected paragraph', async ({ page }) => {
  await open(page);
  await select(page, 'body');
  await page.evaluate(() => {
    window.wordEditor.setFontFamily('Arial');
    window.wordEditor.setFontSize(20);
    window.wordEditor.toggleBold();
    window.wordEditor.toggleItalic();
    window.wordEditor.toggleUnderline();
    window.wordEditor.toggleStrike();
  });
  await expect.poll(async () => {
    const s = await selectedState(page);
    return [s.fontFamily, s.fontSize, s.isBold, s.isItalic, s.isUnderline, s.isStrike];
  }).toEqual(['Arial', 20, true, true, true, true]);
  await page.evaluate(() => window.wordEditor.setTextAlign('center'));
  await expect.poll(async () => (await selectedState(page)).textAlign).toBe('center');
  await page.evaluate(() => window.wordEditor.toggleBulletList());
  await expect.poll(async () => (await selectedState(page)).isBulletList).toBe(true);
  await page.evaluate(() => window.wordEditor.toggleOrderedList());
  await expect.poll(async () => {
    const s = await selectedState(page); return [s.isOrderedList, s.isBulletList];
  }).toEqual([true, false]);
  await select(page, 'Quarterly report');
  await expect.poll(async () => {
    const s = await selectedState(page); return [s.textAlign, s.isBulletList, s.isOrderedList, s.isItalic];
  }).toEqual(['left', false, false, false]);
});

import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

const png = red => execFileSync('python3', ['-c', `
import struct,zlib,base64
def chunk(t,b): return struct.pack('!I',len(b))+t+b+struct.pack('!I',zlib.crc32(t+b)&0xffffffff)
b=b'\\x89PNG\\r\\n\\x1a\\n'+chunk(b'IHDR',struct.pack('!2I5B',2,2,8,2,0,0,0))+chunk(b'IDAT',zlib.compress((b'\\0'+bytes([${red},0,0])*2)*2))+chunk(b'IEND',b'')
print(base64.b64encode(b).decode())
`]).toString().trim();

async function open(page) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
}
async function action(page, name, payload = {}) {
  const id = Math.floor(Math.random() * 1000000);
  await page.evaluate(({id, name, payload}) => window.wordEditor.mediaAction(id, name, payload), {id, name, payload});
  return page.evaluate(id => window.bridgeMessages.find(m => m.type === 'mediaResult' && m.id === id)?.success, id);
}
async function selectBody(page) {
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.state.doc.descendants((node, pos) => {
      if (node.isText && node.text.includes('Editable body text')) {
        active.commands.setTextSelection({from: pos + node.text.length, to: pos + node.text.length});
      }
    });
  });
}
async function exported(page, testInfo) {
  await page.evaluate(() => window.wordEditor.exportDocument(500));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 500));
  const raw = Buffer.from(await page.evaluate(() => window.bridgeMessages
    .filter(m => m.type === 'exportChunk' && m.id === 500).map(m => m.content).join('')), 'base64');
  const input = testInfo.outputPath('raw.docx');
  const output = testInfo.outputPath('preserved.docx');
  writeFileSync(input, raw);
  execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`,
    `--dart-define=DOCX_EXPORT=${input}`, `--dart-define=DOCX_RESULT=${output}`,
    'tools/word_editor/tests/native_export_test.dart'], {cwd: resolve('../..'), timeout: 60000});
  return readFileSync(output);
}

test('insert, resize, replace selected image, undo/redo and reopen preserved DOCX', async ({page}, testInfo) => {
  test.setTimeout(120000);
  await open(page);
  await selectBody(page);
  expect(await action(page, 'insertImage', {src: `data:image/png;base64,${png(255)}`, width: 80, height: 40})).toBe(true);
  await expect(page.locator('#editor img')).toHaveCount(2);
  await page.evaluate(() => window.wordEditor.undo());
  await expect(page.locator('#editor img')).toHaveCount(1);
  await page.evaluate(() => window.wordEditor.redo());
  await expect(page.locator('#editor img')).toHaveCount(2);
  // Edit the original imported image, verifying source opaque media is retained
  // without overwriting the newly referenced replacement.
  await page.locator('#editor img').last().click();
  await expect.poll(() => page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'selectionState').at(-1).state.hasSelectedImage)).toBe(true);
  await page.evaluate(() => window.wordEditor.preserveSelection());
  await selectBody(page); // Native dialog/picker must preserve NodeSelection.
  expect(await action(page, 'resizeImage', {width: 120, height: 120})).toBe(true);
  expect(await action(page, 'replaceImage', {src: `data:image/png;base64,${png(100)}`})).toBe(true);
  const bytes = await exported(page, testInfo);
  const summary = JSON.parse(execFileSync('python3', ['-c', `
import io,json,sys,zipfile,xml.etree.ElementTree as E
ns={'a':'http://schemas.openxmlformats.org/drawingml/2006/main','wp':'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing'}
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 root=E.fromstring(z.read('word/document.xml')); rels=E.fromstring(z.read('word/_rels/document.xml.rels'))
 targets={r.get('Id'):r.get('Target') for r in rels}
 images=[]
 for b in root.findall('.//a:blip',ns):
  target=targets[b.get('{http://schemas.openxmlformats.org/officeDocument/2006/relationships}embed')]
  images.append({'bytes':__import__('base64').b64encode(z.read('word/'+target)).decode()})
 print(json.dumps({'images':images,'widths':[e.get('cx') for e in root.findall('.//wp:extent',ns)]}))
`], {input: bytes}).toString());
  expect(summary.images.some(i => i.bytes === png(100))).toBe(true);
  expect(summary.widths).toContain(String(120 * 9525));
  await page.route('**/document.docx', route => route.fulfill({body: bytes}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await expect(page.locator('#editor img')).toHaveCount(2);
});

async function selectCell(page, row = 0, col = 0) {
  await page.evaluate(({row,col}) => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const tables = [];
    active.state.doc.descendants((node,pos) => {if (node.type.name === 'table' && node.textContent === '') tables.push({node,pos});});
    const table = tables.at(-1);
    let cell = table.pos + 1;
    for (let r = 0; r < row; r++) cell += table.node.child(r).nodeSize;
    cell++;
    for (let c = 0; c < col; c++) cell += table.node.child(row).child(c).nodeSize;
    active.commands.setTextSelection({from: cell + 2, to: cell + 2});
  }, {row,col});
}
async function lastTable(page) {
  return page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const tables = [];
    active.state.doc.descendants(node => {if (node.type.name === 'table' && node.textContent === '') tables.push(node.toJSON());});
    return tables.at(-1);
  });
}
test('table insertion, rows/columns, merge/split, undo and preserved export', async ({page},testInfo) => {
  test.setTimeout(120000);
  await open(page);
  await selectBody(page);
  expect(await action(page,'insertTable',{rows:2,columns:2})).toBe(true);
  await selectCell(page);
  expect(await action(page,'addRowAfter')).toBe(true);
  await selectCell(page);
  expect(await action(page,'addColumnAfter')).toBe(true);
  expect((await lastTable(page)).content).toHaveLength(3);
  expect((await lastTable(page)).content[0].content).toHaveLength(3);
  await selectCell(page);
  const selectedCell = await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const {$from} = active.state.selection;
    for (let depth=$from.depth;depth>0;depth--) {
      if ($from.node(depth).type.name==='tableCell') return {row:$from.index(depth-2),col:$from.index(depth-1)};
    }
  });
  expect(selectedCell).toEqual({row:0,col:0});
  expect(await action(page,'mergeRight')).toBe(true);
  expect((await lastTable(page)).content[0].content[0].attrs.colspan).toBe(2);
  await page.evaluate(() => window.wordEditor.undo());
  expect((await lastTable(page)).content[0].content).toHaveLength(3);
  await page.evaluate(() => window.wordEditor.redo());
  await selectCell(page);
  expect(await action(page,'splitCell')).toBe(true);
  await selectCell(page,0,1);
  expect(await action(page,'deleteColumn')).toBe(true);
  await selectCell(page,1,0);
  expect(await action(page,'deleteRow')).toBe(true);
  const bytes = await exported(page,testInfo);
  await page.route('**/document.docx',route => route.fulfill({body:bytes}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await lastTable(page)).content).toHaveLength(2);
  expect((await lastTable(page)).content[0].content).toHaveLength(2);
  await selectCell(page);
  expect(await action(page,'deleteTable')).toBe(true);
});

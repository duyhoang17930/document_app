import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
async function open(page) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = {postMessage: data => window.bridgeMessages.push(JSON.parse(data))};
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
}
async function select(page, start, end = start, text = 'Editable body text') {
  await page.evaluate(({start,end,text}) => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.state.doc.descendants((node,pos) => {
      if (node.isText && node.text.includes(text)) active.commands.setTextSelection({from:pos+start,to:pos+end});
    });
    active.view.focus();
  }, {start,end,text});
}
const model = page => page.evaluate(() => {
  const primary = window.wordEditor.editor.activeEditor;
  const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
  const breaks = [];
  active.state.doc.descendants((n,p) => {
    if (['hardBreak','lineBreak'].includes(n.type.name) && (n.attrs.pageBreakType ?? n.attrs.lineBreakType) === 'page') breaks.push(p);
  });
  return {breaks, text:active.state.doc.textContent, focused:active.view.hasFocus(),
    before:active.state.selection.$from.nodeBefore?.type.name};
});
async function review(page, action, payload = {}) {
  await page.evaluate(({action,payload}) => window.wordEditor.reviewAction(50,action,payload), {action,payload});
  return page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'reviewState').at(-1).state);
}
async function bytes(page) {
  await page.evaluate(() => window.wordEditor.exportDocument(6000));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 6000 && m.type === 'exportDone'));
  return Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.id === 6000 && m.type === 'exportChunk').map(m => m.content).join('')), 'base64');
}
function summary(data) {
  return JSON.parse(execFileSync('python3', ['-c', `
import sys,io,zipfile,json,xml.etree.ElementTree as E
w='{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 d=E.fromstring(z.read('word/document.xml'))
 p=next(p for p in d.iter(w+'p') if any('Editable' in (n.text or '') for n in p.iter(w+'t')))
 print(json.dumps({'tokens':[(n.text or '') if n.tag==w+'t' else '[PAGE]' for n in p.iter() if n.tag==w+'t' or (n.tag==w+'br' and n.get(w+'type')=='page')], 'breaks':sum(1 for n in d.iter(w+'br') if n.get(w+'type')=='page')}))
`], {input:data}).toString());
}
for (const offset of [0, 9, 18]) {
  test(`Shift+Enter at ${offset} creates a real break and retains caret/history`, async ({page}) => {
    await open(page); await select(page,offset);
    await page.keyboard.press('Shift+Enter');
    expect((await model(page)).breaks).toHaveLength(2);
    // The caret may be normalized into the following editable run.
    expect((await model(page)).focused).toBe(true);
    expect((await model(page)).focused).toBe(true);
    const xml = summary(await bytes(page));
    expect(xml.breaks).toBe(2);
    expect(xml.tokens.join('')).toBe('Editable body text'.slice(0,offset)+'[PAGE]'+'Editable body text'.slice(offset));
    await page.evaluate(() => window.wordEditor.undo());
    expect((await model(page)).breaks).toHaveLength(1);
    await page.evaluate(() => window.wordEditor.redo());
    expect((await model(page)).breaks).toHaveLength(2);
    expect(await page.evaluate(() => window.bridgeMessages.some(m => m.type === 'changed'))).toBe(true);
  });
}
test('selection replacement, Unicode, native save, reopen and toolbar command', async ({page}, info) => {
  test.setTimeout(120000);
  await open(page); await select(page,9,13); await page.keyboard.press('Shift+Enter');
  await page.keyboard.insertText('Tiếng Việt 😀');
  await expect(page.locator('#editor')).toContainText('Tiếng Việt 😀');
  const raw = info.outputPath('raw.docx'), saved = info.outputPath('saved.docx');
  writeFileSync(raw, await bytes(page));
  execFileSync('flutter', ['test','--no-pub','--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`, `--dart-define=DOCX_EXPORT=${raw}`,
    `--dart-define=DOCX_RESULT=${saved}`, 'tools/word_editor/tests/native_export_test.dart'], {cwd:resolve('../..'),timeout:60000});
  expect(summary(readFileSync(saved)).breaks).toBe(2);
  await page.route('**/document.docx', r => r.fulfill({body:readFileSync(saved)})); await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await expect(page.locator('#editor')).toContainText('Tiếng Việt 😀');
  expect((await model(page)).breaks).toHaveLength(2);
  await select(page,0,0,'Second page content');
  await page.evaluate(() => window.wordEditor.mediaAction(901,'insertPageBreak',{}));
  expect(await page.evaluate(() => window.bridgeMessages.find(m => m.type === 'mediaResult' && m.id === 901)?.success)).toBe(true);
  expect((await model(page)).breaks).toHaveLength(3);
});
test('Ctrl+Enter remains supported and normal Enter does not insert a page break', async ({page}) => {
  await open(page); await select(page,9); await page.keyboard.press('Control+Enter');
  expect((await model(page)).breaks).toHaveLength(2);
  await page.keyboard.press('Enter');
  expect((await model(page)).breaks).toHaveLength(2);
});
test('composition and comment inputs are ignored; duplicate beforeinput is consumed', async ({page}) => {
  await open(page); await select(page,9);
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    const dom = active.view.dom;
    dom.dispatchEvent(new CompositionEvent('compositionstart',{bubbles:true,data:'Việ'}));
    dom.dispatchEvent(new KeyboardEvent('keydown',{key:'Enter',shiftKey:true,isComposing:true,bubbles:true,cancelable:true}));
    dom.dispatchEvent(new CompositionEvent('compositionend',{bubbles:true,data:'Việt'}));
  });
  expect((await model(page)).breaks).toHaveLength(1);
  await page.evaluate(() => {const input=document.createElement('textarea'); document.body.append(input); input.focus();});
  await page.keyboard.press('Shift+Enter');
  expect((await model(page)).breaks).toHaveLength(1);
  await select(page,9);
  // Wait for ProseMirror's composition-end grace period before a fresh key.
  await page.waitForTimeout(100);
  await page.keyboard.down('Shift'); await page.keyboard.down('Enter');
  await page.evaluate(() => {
    const p=window.wordEditor.editor.activeEditor, a=p.presentationEditor?.getActiveEditor?.() ?? p;
    a.view.dom.dispatchEvent(new InputEvent('beforeinput',{inputType:'insertLineBreak',bubbles:true,cancelable:true}));
  });
  await page.keyboard.up('Enter'); await page.keyboard.up('Shift');
  expect((await model(page)).breaks).toHaveLength(2);
});
test('tracked page break and replaced text accept/reject without losing revisions', async ({page}, info) => {
  test.setTimeout(120000);
  await open(page); await review(page,'author',{name:'Nguyễn B'}); await review(page,'tracking',{enabled:true});
  await select(page,9,13); await page.keyboard.press('Shift+Enter');
  const pending=await review(page,'refresh');
  expect(pending.changes.length).toBeGreaterThan(0);
  expect(pending.changes.some(c=>c.author==='Nguyễn B')).toBe(true);
  const raw=info.outputPath('tracked-break.docx'), saved=info.outputPath('tracked-break-saved.docx');
  writeFileSync(raw, await bytes(page));
  const count=execFileSync('python3',['-c',`
import zipfile,sys,xml.etree.ElementTree as E
with zipfile.ZipFile(sys.argv[1]) as z:
 d=E.fromstring(z.read('word/document.xml'))
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
 print(len(d.findall('.//w:ins//w:br[@w:type="page"]',ns)))
`,raw]).toString().trim();
  expect(count).toBe('1');
  execFileSync('flutter',['test','--no-pub','--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`,`--dart-define=DOCX_EXPORT=${raw}`,
    `--dart-define=DOCX_RESULT=${saved}`,'--dart-define=DOCX_REVIEW_TRACKING=true',
    'tools/word_editor/tests/native_export_test.dart'],{cwd:resolve('../..'),timeout:60000});
  await page.route('**/document.docx',r=>r.fulfill({body:readFileSync(saved)}));
  await page.goto('/?mode=editing&tracking=1');
  await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
  expect((await review(page,'refresh')).changes.length).toBeGreaterThan(0);
  await review(page,'rejectAll');
  expect((await model(page)).breaks).toHaveLength(1);
  await expect(page.locator('#editor')).toContainText('Editable body text');
  await select(page,9); await page.keyboard.press('Shift+Enter'); await review(page,'acceptAll');
  expect((await model(page)).breaks).toHaveLength(2);
  expect((await review(page,'refresh')).changes).toHaveLength(0);
});
test('table positions refuse the command without changing text or breaks', async ({page}) => {
  await open(page); await select(page,0,0,'Product'); const before=await model(page);
  await page.keyboard.press('Shift+Enter');
  expect((await model(page)).breaks).toEqual(before.breaks);
  expect((await model(page)).text).toBe(before.text);
  expect(await page.evaluate(() => window.bridgeMessages.some(m=>m.type==='commandNotice'))).toBe(true);
});


test('page break on a twelve-page document reveals caret above keyboard once', async ({page}) => {
  await page.setViewportSize({width:390,height:500});
  const input=execFileSync('python3',['-c',`
import zipfile,io,sys
with zipfile.ZipFile('tests/fixture.docx') as z:
 b=io.BytesIO()
 with zipfile.ZipFile(b,'w') as out:
  for name in z.namelist():
   value=z.read(name)
   if name=='word/document.xml':
    pages=''.join('<w:p><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>PAGE-'+str(i)+' Tiếng Việt</w:t></w:r></w:p>' for i in range(3,13))
    value=value.decode().replace('<w:sectPr>',pages+'<w:sectPr>',1).encode()
   out.writestr(name,value)
 sys.stdout.buffer.write(b.getvalue())
`]);
  await page.route('**/document.docx',r=>r.fulfill({body:input}));
  await open(page);
  await page.evaluate(()=>window.wordEditor.goToPage(777,12));
  const last=page.locator('[data-page-number]').getByText('PAGE-12 Tiếng Việt',{exact:true}).last();
  await last.scrollIntoViewIfNeeded(); await last.click();
  await select(page,8,8,'PAGE-12 Tiếng Việt');
  await page.setViewportSize({width:390,height:340});
  await page.evaluate(()=>window.wordEditor.viewportChanged({keyboardVisible:true}));
  await page.keyboard.press('Shift+Enter');
  const caret=()=>page.evaluate(()=>{
    const p=window.wordEditor.editor.activeEditor, a=p.presentationEditor?.getActiveEditor?.() ?? p;
    const rect=p.presentationEditor.coordsAtPos(a.state.selection.head);
    return {top:rect?.top,bottom:rect?.bottom,scroll:window.scrollY,focused:a.view.hasFocus()};
  });
  await expect.poll(async()=>{
    const c=await caret(); return c.focused && c.top>=10 && c.bottom<=330;
  }).toBe(true);
  const stable=await caret();
  await page.waitForTimeout(300);
  expect((await caret()).scroll).toBeCloseTo(stable.scroll,0);
  await page.keyboard.insertText('Tiếp tục 😀');
  await expect(page.locator('#editor')).toContainText('Tiếp tục 😀');
});


for (const {text, offset} of [{text:'Quarterly report',offset:0},{text:'Second page content',offset:19}]) {
  test(`document boundary page break: ${text}`, async ({page}) => {
    await open(page); await select(page,offset,offset,text);
    await page.keyboard.press('Shift+Enter');
    expect((await model(page)).breaks).toHaveLength(2);
    expect((await model(page)).focused).toBe(true);
    await page.evaluate(() => window.wordEditor.undo());
    expect((await model(page)).breaks).toHaveLength(1);
    await page.evaluate(() => window.wordEditor.redo());
    expect((await model(page)).breaks).toHaveLength(2);
    await page.keyboard.insertText('Nhập tiếp 😀');
    const data=await bytes(page);
    const tokens=execFileSync('python3',['-c',`
import io,zipfile,sys,xml.etree.ElementTree as E
w='{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 d=E.fromstring(z.read('word/document.xml'))
 p=next(p for p in d.iter(w+'p') if 'Nhập tiếp' in ''.join(n.text or '' for n in p.iter(w+'t')))
 print(''.join((n.text or '') if n.tag==w+'t' else '[PAGE]' for n in p.iter() if n.tag==w+'t' or (n.tag==w+'br' and n.get(w+'type')=='page')))
`],{input:data}).toString().trim();
    expect(tokens).toBe(text.slice(0,offset)+'[PAGE]Nhập tiếp 😀'+text.slice(offset));
  });
}


test('page break in a new empty document leaves typing on the following page', async ({page}) => {
  const input=execFileSync('python3',['-c',`
from zipfile import ZipFile
from io import BytesIO
import sys
out=BytesIO()
with ZipFile('tests/fixture.docx') as z, ZipFile(out,'w') as dst:
 for name in z.namelist():
  data=z.read(name)
  if name=='word/document.xml':
   s=data.decode(); a=s.index('<w:body>')+len('<w:body>'); b=s.index('<w:sectPr>')
   data=(s[:a]+'<w:p><w:r><w:t/></w:r></w:p>'+s[b:]).encode()
  dst.writestr(name,data)
sys.stdout.buffer.write(out.getvalue())
`]);
  await page.route('**/document.docx',r=>r.fulfill({body:input}));
  await open(page);
  await page.evaluate(()=>{
    const p=window.wordEditor.editor.activeEditor,a=p.presentationEditor?.getActiveEditor?.() ?? p;
    a.view.focus();
  });
  await page.keyboard.press('Shift+Enter');
  await page.keyboard.insertText('Tài liệu mới 😀');
  const data=await bytes(page);
  const tokens=execFileSync('python3',['-c',`
import io,zipfile,sys,xml.etree.ElementTree as E
w='{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 d=E.fromstring(z.read('word/document.xml'))
 print(''.join((n.text or '') if n.tag==w+'t' else '[PAGE]' for n in d.iter() if n.tag==w+'t' or (n.tag==w+'br' and n.get(w+'type')=='page')))
`],{input:data}).toString().trim();
  expect(tokens).toBe('[PAGE]Tài liệu mới 😀');
});


test('tracked typing after a leading page break stays after it and rejects cleanly', async ({page}) => {
  await open(page);
  await review(page,'tracking',{enabled:true});
  await select(page,0,0,'Quarterly report');
  await page.keyboard.press('Shift+Enter');
  await page.keyboard.insertText('Sau ngắt trang 😀');
  const data=await bytes(page);
  const tokens=execFileSync('python3',['-c',`
import io,sys,zipfile,xml.etree.ElementTree as E
w='{http://schemas.openxmlformats.org/wordprocessingml/2006/main}'
with zipfile.ZipFile(io.BytesIO(sys.stdin.buffer.read())) as z:
 d=E.fromstring(z.read('word/document.xml'))
 p=next(p for p in d.iter(w+'p') if any('Quarterly' in (n.text or '') for n in p.iter(w+'t')))
 print(''.join((n.text or '') if n.tag==w+'t' else '[PAGE]' for n in p.iter() if n.tag==w+'t' or (n.tag==w+'br' and n.get(w+'type')=='page')))
`],{input:data}).toString().trim();
  expect(tokens).toBe('[PAGE]Sau ngắt trang 😀Quarterly report');
  await review(page,'rejectAll');
  expect((await model(page)).breaks).toHaveLength(1);
  expect((await model(page)).text).not.toContain('Sau ngắt trang');
});

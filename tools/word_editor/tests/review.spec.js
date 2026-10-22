import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

async function open(page) {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
}
async function action(page, action, payload = {}) {
  const id = Math.floor(Math.random() * 10000000);
  await page.evaluate(({id, action, payload}) => window.wordEditor.reviewAction(id, action, payload), {id, action, payload});
  return page.evaluate(id => window.bridgeMessages.find(m => m.type === 'reviewResult' && m.id === id)?.success, id);
}
const state = page => page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'reviewState').at(-1)?.state);
async function select(page, text, length = text.length) {
  await page.evaluate(({text, length}) => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.state.doc.descendants((n,p) => {
      if (n.isText && n.text.includes(text)) {
        const from = p + n.text.indexOf(text);
        active.commands.setTextSelection({from, to: from + length});
      }
    });
  }, {text, length});
}

test('saving after undoing a comment does not resurrect it on reopen', async ({page}) => {
  await open(page);
  await select(page, 'Editable body text');
  expect(await action(page, 'comment', {text:'Undo this comment'})).toBe(true);
  await page.evaluate(() => window.wordEditor.undo());
  await action(page, 'refresh');
  expect((await state(page)).comments).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.exportDocument(700));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 700));
  const bytes = Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 700).map(m => m.content).join('')), 'base64');
  await page.route('**/document.docx', r => r.fulfill({body:bytes}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).comments).toHaveLength(0);
});

test('track typing, hide markup without mutation, accept/reject and undo', async ({page}) => {
  await open(page);
  expect(await action(page, 'author', {name: 'Nguyễn B'})).toBe(true);
  expect(await action(page, 'tracking', {enabled: true})).toBe(true);
  await select(page, 'Editable body text');
  await page.evaluate(() => window.wordEditor.insertText('Reviewed text'));
  await expect.poll(async () => (await state(page)).changes.length).toBeGreaterThan(0);
  const before = await state(page);
  expect(before.changes.some(c => c.author === 'Nguyễn B')).toBe(true);
  const revision = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1).revision);
  expect(await action(page, 'showChanges', {enabled: false})).toBe(true);
  expect((await state(page)).changes).toEqual(before.changes);
  expect(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1).revision)).toBe(revision);
  expect(await action(page, 'showChanges', {enabled: true})).toBe(true);
  expect(await action(page, 'markupMode', {mode:'original'})).toBe(true);
  expect((await state(page)).markupMode).toBe('original');
  expect((await state(page)).changes).toEqual(before.changes);
  expect(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1).revision)).toBe(revision);
  expect(await action(page, 'markupMode', {mode:'review'})).toBe(true);

  for (const c of before.changes) expect(await action(page, 'reject', {id:c.id})).toBe(true);
  await expect(page.locator('#editor')).toContainText('Editable body text');
  expect((await state(page)).changes).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.undo());
  await action(page, 'refresh');
  expect((await state(page)).changes.length).toBeGreaterThan(0);
  for (const change of (await state(page)).changes) {
    expect(await action(page, 'accept', {id: change.id})).toBe(true);
  }
  expect((await state(page)).changes).toHaveLength(0);
  expect(await action(page, 'reject', {id:'missing-id'})).toBe(false);
});

test('comment selection is preserved across a dialog, survives native export and reopen', async ({page}, info) => {
  test.setTimeout(120000);
  await open(page);
  expect(await action(page, 'author', {name: 'B Reviewer'})).toBe(true);
  await select(page, 'Editable body text');
  await page.evaluate(() => window.wordEditor.preserveSelection());
  await select(page, 'Quarterly report');
  const text = '<b>Góp ý & kiểm tra</b>\nDòng thứ hai';
  expect(await action(page, 'comment', {text})).toBe(true);
  const comments = (await state(page)).comments;
  expect(comments).toHaveLength(1);
  expect(comments[0].text).toBe(text);
  expect(comments[0].author).toBe('B Reviewer');
  await page.evaluate(() => window.wordEditor.undo());
  await action(page, 'refresh');
  expect((await state(page)).comments).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.redo());
  await action(page, 'refresh');
  expect((await state(page)).comments).toHaveLength(1);
  expect((await state(page)).comments[0].text).toBe(text);
  await select(page, 'Quarterly report');
  const beforeNavigation = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1)?.revision);
  expect(await action(page, 'selectComment', {id: comments[0].id})).toBe(true);
  expect(await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    return active.state.selection.$from.parent.textContent;
  })).toContain('Editable body text');
  expect(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed').at(-1)?.revision)).toBe(beforeNavigation);
  await page.evaluate(() => window.wordEditor.exportDocument(600));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 600 && m.type === 'exportDone'));
  const bytes = Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 600).map(m => m.content).join('')), 'base64');
  const input = info.outputPath('raw.docx'), output = info.outputPath('preserved.docx');
  writeFileSync(input, bytes);
  execFileSync('flutter', ['test','--no-pub','--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`, `--dart-define=DOCX_EXPORT=${input}`,
    `--dart-define=DOCX_RESULT=${output}`, 'tools/word_editor/tests/native_export_test.dart'],
    {cwd: resolve('../..'), timeout:60000});
  await page.route('**/document.docx', r => r.fulfill({body:readFileSync(output)}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).comments[0].text).toBe(text);
  expect((await state(page)).comments[0].author).toBe('B Reviewer');
  await select(page, 'Quarterly report');
  expect(await action(page, 'comment', {text:'Second comment'})).toBe(true);
  await page.evaluate(() => window.wordEditor.exportDocument(601));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 601 && m.type === 'exportDone'));
  const secondRaw = info.outputPath('second-raw.docx'), secondOut = info.outputPath('second-preserved.docx');
  writeFileSync(secondRaw, Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.id === 601 && m.type === 'exportChunk').map(m => m.content).join('')), 'base64'));
  execFileSync('flutter', ['test','--no-pub','--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${output}`, `--dart-define=DOCX_EXPORT=${secondRaw}`,
    `--dart-define=DOCX_RESULT=${secondOut}`, 'tools/word_editor/tests/native_export_test.dart'], {cwd:resolve('../..'),timeout:60000});
  await page.unroute('**/document.docx');
  await page.route('**/document.docx', r => r.fulfill({body:readFileSync(secondOut)}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).comments.map(c => c.text)).toEqual(expect.arrayContaining([text, 'Second comment']));
});

test('pending revisions survive native export and reopen; imported tracking starts clean', async ({page}, info) => {
  test.setTimeout(120000);
  await open(page);
  await action(page, 'author', {name: 'Reviewer B'});
  await action(page, 'tracking', {enabled:true});
  await select(page, 'Editable body text');
  await page.evaluate(() => window.wordEditor.insertText('Tracked replacement'));
  await expect.poll(async () => (await state(page)).changes.length).toBeGreaterThan(0);
  await page.evaluate(() => window.wordEditor.exportDocument(900));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 900));
  const bytes = Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 900).map(m => m.content).join('')), 'base64');
  const input = info.outputPath('tracked-raw.docx'), output = info.outputPath('tracked-preserved.docx');
  writeFileSync(input, bytes);
  execFileSync('flutter', ['test','--no-pub','--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`, `--dart-define=DOCX_EXPORT=${input}`,
    `--dart-define=DOCX_RESULT=${output}`, '--dart-define=DOCX_REVIEW_TRACKING=true',
    'tools/word_editor/tests/native_export_test.dart'], {cwd:resolve('../..'), timeout:60000});
  const summary = JSON.parse(execFileSync('python3', ['-c', `
import json,sys,zipfile,xml.etree.ElementTree as E
with zipfile.ZipFile(sys.argv[1]) as z:
 ns={'w':'http://schemas.openxmlformats.org/wordprocessingml/2006/main'}
 doc=E.fromstring(z.read('word/document.xml'))
 settings=E.fromstring(z.read('word/settings.xml'))
 print(json.dumps({'inserted': ''.join(n.text or '' for n in doc.findall('.//w:ins//w:t',ns)), 'deleted': ''.join(n.text or '' for n in doc.findall('.//w:del//w:delText',ns)), 'tracking':settings.find('w:trackRevisions',ns) is not None}))
`, output]).toString());
  expect(summary.inserted).toContain('Tracked replacement');
  expect(summary.deleted).toContain('Editable body text');
  expect(summary.tracking).toBe(true);
  await page.route('**/document.docx', r => r.fulfill({body:readFileSync(output)}));
  // OfflineWordServer derives this query flag from the source settings in an isolate.
  await page.goto('/?mode=editing&tracking=1');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).tracking).toBe(true);
  expect((await state(page)).changes.length).toBeGreaterThan(0);
  expect(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'changed'))).toHaveLength(0);
  for (const c of (await state(page)).changes) expect(await action(page,'reject',{id:c.id})).toBe(true);
  await expect(page.locator('#editor')).toContainText('Editable body text');
});


test('bulk decisions and comment edit/delete preserve real anchors and export', async ({page}, info) => {
  test.setTimeout(120000);
  await open(page);
  await action(page, 'author', {name:'Nguyễn B'});
  await select(page, 'Editable body text');
  expect(await action(page, 'comment', {text:'Original comment'})).toBe(true);
  const id = (await state(page)).comments[0].id;
  const updated = '<b>Ý kiến & sửa</b>\nDòng 2 😀';
  expect(await action(page, 'editComment', {id, text:updated})).toBe(true);
  expect((await state(page)).comments[0].text).toBe(updated);
  await action(page, 'tracking', {enabled:true});
  await select(page, 'Quarterly report');
  await page.evaluate(() => window.wordEditor.insertText('Báo cáo mới 😀'));
  await select(page, 'Second page content');
  await page.evaluate(() => window.wordEditor.insertText('Trang thứ hai'));
  await expect.poll(async () => (await state(page)).changes.length).toBeGreaterThan(1);
  expect(await action(page, 'rejectAll')).toBe(true);
  expect((await state(page)).changes).toHaveLength(0);
  await expect(page.locator('#editor')).toContainText('Quarterly report');
  await expect(page.locator('#editor')).toContainText('Second page content');
  expect((await state(page)).comments[0].text).toBe(updated);
  await select(page, 'Quarterly report');
  await page.evaluate(() => window.wordEditor.insertText('Accepted text'));
  expect(await action(page, 'acceptAll')).toBe(true);
  expect((await state(page)).changes).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.exportDocument(1200));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 1200));
  const bytes = Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 1200).map(m => m.content).join('')), 'base64');
  await page.route('**/document.docx', r => r.fulfill({body:bytes}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).comments[0].text).toBe(updated);
  const reopenedId = (await state(page)).comments[0].id;
  expect(await action(page, 'selectComment', {id:reopenedId})).toBe(true);
  expect(await action(page, 'deleteComment', {id:reopenedId})).toBe(true);
  expect((await state(page)).comments).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.undo());
  await action(page, 'refresh');
  expect((await state(page)).comments).toHaveLength(1);
  expect(await action(page, 'deleteComment', {id:'missing'})).toBe(false);
  await page.evaluate(() => window.wordEditor.redo());
  await action(page, 'refresh');
  expect((await state(page)).comments).toHaveLength(0);
  await page.evaluate(() => window.wordEditor.exportDocument(1201));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 1201));
  const source = info.outputPath('with-comment.docx'), raw = info.outputPath('deleted.docx'), result = info.outputPath('deleted-preserved.docx');
  writeFileSync(source, bytes);
  writeFileSync(raw, Buffer.from(await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 1201).map(m => m.content).join('')), 'base64'));
  execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${source}`, `--dart-define=DOCX_EXPORT=${raw}`,
    `--dart-define=DOCX_RESULT=${result}`, 'tools/word_editor/tests/native_export_test.dart'], {cwd:resolve('../..'),timeout:60000});
  await page.unroute('**/document.docx');
  await page.route('**/document.docx', r => r.fulfill({body:readFileSync(result)}));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  expect((await state(page)).comments).toHaveLength(0);
});


test('tracking off retains older revisions and plain edits create none; anchor maps through edits', async ({page}) => {
  await open(page);
  await select(page, 'Editable body text');
  await action(page, 'comment', {text:'Anchored comment'});
  const comment = (await state(page)).comments[0];
  await select(page, 'Editable body text', 0);
  await page.evaluate(() => window.wordEditor.insertText('Trước 😀 '));
  expect(await action(page, 'selectComment', {id:comment.id})).toBe(true);
  expect((await state(page)).comments[0].anchorText).toContain('Editable body text');
  await action(page, 'tracking', {enabled:true});
  await select(page, 'Quarterly report');
  await page.evaluate(() => window.wordEditor.insertText('Báo cáo đã sửa'));
  const pending = (await state(page)).changes;
  expect(pending.length).toBeGreaterThan(0);
  await action(page, 'tracking', {enabled:false});
  await select(page, 'Second page content');
  await page.evaluate(() => window.wordEditor.insertText('Sửa thường không theo dõi 😀'));
  expect((await state(page)).tracking).toBe(false);
  expect((await state(page)).changes.map(c => c.id)).toEqual(pending.map(c => c.id));
  expect(await action(page, 'selectComment', {id:comment.id})).toBe(true);
});


test('tracked native paste preserves Vietnamese and emoji; formatting can be rejected', async ({page}) => {
  await open(page);
  await action(page, 'author', {name:'Nguyễn B'});
  await action(page, 'tracking', {enabled:true});
  await select(page, 'Editable body text');
  await page.evaluate(() => window.wordEditor.toggleBold());
  await action(page, 'refresh');
  const formatting = (await state(page)).changes.filter(c => ['format', 'formatting'].includes(c.kind));
  expect(formatting.length).toBeGreaterThan(0);
  for (const entry of formatting) expect(await action(page, 'reject', {id:entry.id})).toBe(true);
  await select(page, 'Editable body text');
  const pasted = 'Tiếng Việt: Nguyễn B 😀 👩‍💻 <b>văn bản</b>';
  await page.evaluate(text => window.wordEditor.paste(text), pasted);
  await action(page, 'refresh');
  expect((await state(page)).changes.some(c => c.text.includes('Nguyễn B'))).toBe(true);
  expect(await action(page, 'acceptAll')).toBe(true);
  await expect(page.locator('#editor')).toContainText(pasted);
});

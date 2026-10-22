import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

function nativeExport(raw, testInfo, suffix) {
  const input = testInfo.outputPath(`raw-${suffix}.docx`);
  const output = testInfo.outputPath(`preserved-${suffix}.docx`);
  writeFileSync(input, raw);
  execFileSync('flutter', [
    'test', '--no-pub', '--reporter=expanded',
    `--dart-define=DOCX_SOURCE=${resolve('tests/fixture.docx')}`,
    `--dart-define=DOCX_EXPORT=${input}`,
    `--dart-define=DOCX_RESULT=${output}`,
    'tools/word_editor/tests/native_export_test.dart',
  ], { cwd: resolve('../..'), timeout: 60000 });
  return readFileSync(output);
}

async function exportedBytes(page, id) {
  await page.evaluate(id => window.wordEditor.exportDocument(id), id);
  await page.waitForFunction(id => window.bridgeMessages.some(m =>
    m.id === id && (m.type === 'exportDone' || m.type === 'exportError')), id);
  const messages = await page.evaluate(id => window.bridgeMessages.filter(m => m.id === id), id);
  expect(messages.find(m => m.type === 'exportError')).toBeUndefined();
  return Buffer.from(messages.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64');
}

test('edit, export and reopen retain table, image, breaks, stories and opaque entries', async ({ page }, testInfo) => {
  test.setTimeout(120000);
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    let start;
    active.state.doc.descendants((node, pos) => {
      if (node.isText && node.text.includes('Editable body text')) start = pos;
    });
    if (start === undefined) throw new Error('Missing body text');
    active.commands.setTextSelection({ from: start, to: start + 'Editable body text'.length });
    window.wordEditor.paste('Nội dung đã sửa & <giữ nguyên> 😀');
  });
  const bytes = nativeExport(await exportedBytes(page, 201), testInfo, 'first');
  const original = readFileSync(new URL('./fixture.docx', import.meta.url));
  writeFileSync(testInfo.outputPath('exported.docx'), bytes);
  const summary = JSON.parse(execFileSync('python3', ['tests/inspect_export.py'], {
    input: JSON.stringify({ original: original.toString('base64'), exported: bytes.toString('base64') }),
  }).toString());
  expect(summary.text).toContain('Nội dung đã sửa & <giữ nguyên> 😀');
  expect(summary.text).not.toContain('Editable body text');
  expect(summary.cells).toEqual(['Product', 'Amount', 'Apples', '100']);
  expect(summary.pageBreaks).toBe(1);
  expect(summary.header).toContain('Company header');
  expect(summary.footer).toContain('Confidential footer');
  expect(summary.opaqueEqual).toBe(true);
  expect(summary.imageEqual).toBe(true);
  expect(summary.dangling).toEqual([]);
  await page.route('**/document.docx', route => route.fulfill({
    body: bytes, contentType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  }));
  await page.reload();
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
  await expect(page.locator('#editor')).toContainText('Nội dung đã sửa & <giữ nguyên> 😀');
  await expect(page.locator('#editor img')).toHaveCount(1);
  await expect(page.locator('#editor')).toContainText('Apples');
  const second = nativeExport(await exportedBytes(page, 202), testInfo, 'second');
  const again = JSON.parse(execFileSync('python3', ['tests/inspect_export.py'], {
    input: JSON.stringify({ original: original.toString('base64'), exported: second.toString('base64') }),
  }).toString());
  expect(again.opaqueEqual).toBe(true);
  expect(again.pageBreaks).toBe(1);
});

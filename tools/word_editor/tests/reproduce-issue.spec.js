import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

test('reproduce multi-page with fldSimple in footer', async ({ page }, testInfo) => {
  test.setTimeout(180000);
  // Generate multi-page fixture using save-pdf-fixture.py 4
  const source = execFileSync('python3', ['-c', `
import sys, zipfile, io
with zipfile.ZipFile('tests/fixture.docx') as z:
    parts = {n: z.read(n) for n in z.namelist()}
parts['word/footer1.xml'] = b'<w:ftr xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:r><w:t>FOOTER - Trang </w:t></w:r><w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p></w:ftr>'
out = io.BytesIO()
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for n, d in parts.items(): z.writestr(n, d)
sys.stdout.buffer.write(out.getvalue())
`]);
  const sourcePath = testInfo.outputPath('source.docx');
  writeFileSync(sourcePath, source);

  await page.route('**/document.docx', r => r.fulfill({ body: source }));
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: value => window.bridgeMessages.push(JSON.parse(value)) };
  });

  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));

  // Edit on page 1
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    let position;
    active.state.doc.descendants((n, p) => {
      if (n.isText && n.text.includes('Quarterly report')) position = p;
    });
    if (position === undefined) throw new Error('Missing Quarterly report');
    active.commands.setTextSelection(position);
    window.wordEditor.insertText('EDITED-PAGE-1 ');
  });

  // Export from JS
  await page.evaluate(() => window.wordEditor.exportDocument(1));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.id === 1 && (m.type === 'exportDone' || m.type === 'exportError')));
  const messages = await page.evaluate(() => window.bridgeMessages.filter(m => m.id === 1));
  const err = messages.find(m => m.type === 'exportError');
  if (err) console.log('JS exportError:', err);
  expect(err).toBeUndefined();

  const raw = testInfo.outputPath('raw-1.docx');
  const saved = testInfo.outputPath('saved-1.docx');
  const rawBytes = Buffer.from(messages.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64');
  writeFileSync(raw, rawBytes);

  // Inspect raw footer1.xml
  const rawFooter = execFileSync('python3', ['-c', `
import zipfile
with zipfile.ZipFile('${raw}') as z:
    if 'word/footer1.xml' in z.namelist():
        print('raw footer1.xml:', z.read('word/footer1.xml').decode('utf-8'))
    else:
        print('raw footer1.xml NOT IN EXPORT!')
`]).toString();
  console.log(rawFooter);

  // Run native export test (Dart preservation + validation)
  try {
    const dartOut = execFileSync('/home/hieu/Documents/development/flutter/bin/flutter', [
      'test', '--no-pub', '--reporter=expanded',
      '--dart-define=FULL_WORD_SAVE=true',
      `--dart-define=DOCX_SOURCE=${sourcePath}`,
      `--dart-define=DOCX_EXPORT=${raw}`,
      `--dart-define=DOCX_RESULT=${saved}`,
      'tools/word_editor/tests/native_export_test.dart',
    ], { cwd: resolve('../..'), timeout: 60000 }).toString();
    console.log('Dart output:', dartOut);
  } catch (e) {
    console.log('Dart FAILED with stdout:', e.stdout?.toString());
    console.log('Dart FAILED with stderr:', e.stderr?.toString());
    throw e;
  }
});


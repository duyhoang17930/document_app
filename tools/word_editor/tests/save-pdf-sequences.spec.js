import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

test.use({ viewport: { width: 390, height: 700 }, isMobile: true, hasTouch: true });

for (const pages of [1, 4]) {
  for (const sequence of ['edit-save', 'pdf-edit-save', 'edit-pdf-save', 'cancel-edit-save', 'error-edit-save']) {
    test(`${pages} pages: ${sequence}`, async ({ page, context }, info) => {
      test.setTimeout(180000);
      const source = execFileSync('python3', ['tests/save-pdf-fixture.py', String(pages)]);
      const sourcePath = info.outputPath('source.docx');
      writeFileSync(sourcePath, source);
      await page.route('**/document.docx', r => r.fulfill({ body: source }));
      await page.addInitScript(() => {
        window.bridgeMessages = [];
        window.WordBridge = { postMessage: value => window.bridgeMessages.push(JSON.parse(value)) };
      });
      await page.goto('/?mode=editing');
      await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
      let id = 0;
      const trace = [];
      async function snapshot() {
        const request = ++id;
        const started = Date.now();
        await page.evaluate(id => window.wordEditor.exportDocument(id), request);
        const messages = await page.evaluate(id => window.bridgeMessages.filter(m => m.id === id), request);
        expect(messages.find(m => m.type === 'exportError')).toBeUndefined();
        expect(messages.find(m => m.type === 'exportDone')).toBeDefined();
        const raw = info.outputPath(`raw-${id}.docx`);
        const saved = info.outputPath(`saved-${id}.docx`);
        writeFileSync(raw, Buffer.from(messages.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64'));
        execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
          '--dart-define=FULL_WORD_SAVE=true', `--dart-define=DOCX_SOURCE=${sourcePath}`,
          `--dart-define=DOCX_EXPORT=${raw}`, `--dart-define=DOCX_RESULT=${saved}`,
          'tools/word_editor/tests/native_export_test.dart'], { cwd: resolve('../..'), timeout: 60000 });
        trace.push({ request, ms: Date.now() - started, chunks: messages.filter(m => m.type === 'exportChunk').length,
          native: JSON.parse(readFileSync(`${saved}.trace.json`)) });
        writeFileSync(info.outputPath('trace.json'), JSON.stringify(trace));
        return readFileSync(saved);
      }
      async function edit() {
        await page.evaluate(pages => {
          const primary = window.wordEditor.editor.activeEditor;
          const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
          let position;
          active.state.doc.descendants((n, p) => { if (n.isText && n.text.includes(`MARKER-PAGE-${pages}`)) position = p; });
          if (position === undefined) throw new Error('Missing fixture paragraph');
          active.commands.setTextSelection(position);
          window.wordEditor.insertText('EDITED-CURRENT ');
        }, pages);
      }
      async function pdf(mode = 'success', edited = false) {
        const bytes = await snapshot();
        const render = await context.newPage();
        try {
          await render.route('**/document.docx', r => r.fulfill({ body: bytes }));
          await render.route('**/ink.json', r => r.fulfill({ json: { version: 1, strokes: [] } }));
          if (mode === 'error') await render.route('**/document.docx', r => r.fulfill({ status: 500 }));
          await render.goto('/pdf.html');
          await render.waitForFunction(() => window.pdfDimensions || window.pdfFailure);
          if (mode === 'error') { expect(await render.evaluate(() => window.pdfFailure)).toBeDefined(); return; }
          expect(await render.evaluate(() => window.pdfFailure)).toBeUndefined();
          if (mode === 'cancel') return;
          const dimensions = await render.evaluate(() => window.pdfDimensions);
          expect(dimensions).toHaveLength(pages);
          let text = '';
          for (let i = 0; i < dimensions.length; i++) {
            await render.evaluate(i => window.wordPdf.page(i), i);
            const path = info.outputPath(`pdf-${id}-${i}.pdf`);
            await render.pdf({ path, width: `${dimensions[i].width / 96}in`, height: `${dimensions[i].height / 96}in`, printBackground: true });
            text += execFileSync('pdftotext', [path, '-']).toString();
          }
          expect(text).toContain(`MARKER-PAGE-${pages}`);
          expect(text.includes('EDITED-CURRENT')).toBe(edited);
        } finally { await render.close(); }
      }
      if (sequence === 'pdf-edit-save') await pdf();
      if (sequence.startsWith('cancel')) await pdf('cancel');
      if (sequence.startsWith('error')) await pdf('error');
      await edit();
      if (sequence === 'edit-pdf-save') await pdf('success', true);
      const saved = await snapshot();
      // A second isolated renderer must never replace/destroy the live editor.
      expect(await page.evaluate(() => !!window.wordEditor.editor.activeEditor)).toBe(true);
      await page.unroute('**/document.docx');
      await page.route('**/document.docx', r => r.fulfill({ body: saved }));
      await page.reload();
      await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
      await expect(page.locator('#editor')).toContainText('EDITED-CURRENT');
      if (sequence === 'edit-save') await pdf('success', true);
    });
  }
}

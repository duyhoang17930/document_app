import {test, expect} from '@playwright/test';
import {execFileSync} from 'node:child_process';
import {readFileSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';

for (const pages of [49,50,70,100]) {
  test(`${pages} pages: indented control properties survive edited export`, async ({page}, info) => {
    test.setTimeout(240000);
    const source = info.outputPath('source.docx');
    const stats = JSON.parse(execFileSync('python3', ['tests/preservation-fixture.py', String(pages), source]));
    let opening = readFileSync(source);
    await page.route('**/document.docx', route => route.fulfill({body: opening}));
    await page.addInitScript(() => {
      window.bridgeMessages = [];
      window.WordBridge = {postMessage: m => window.bridgeMessages.push(JSON.parse(m))};
    });
    await page.goto('/?mode=editing');
    await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
    const actualPages = await page.evaluate(() => window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length);
    expect(actualPages).toBe(pages);
    for (const pass of [1,2]) {
      await page.evaluate(({pages,pass}) => {
        const primary = window.wordEditor.editor.activeEditor;
        const editor = primary.presentationEditor?.getActiveEditor?.() ?? primary;
        const targets = [...new Set([1,Math.ceil(pages/2),pages])];
        const positions = [];
        editor.state.doc.descendants((node,pos) => {
          if (node.isText && targets.some(n => node.text.includes(`PAGE-${String(n).padStart(3,'0')}`))) positions.push(pos);
        });
        if (positions.length !== targets.length) throw new Error('Missing markers');
        for (const pos of positions.reverse()) {
          if (!editor.commands.setTextSelection({from:pos,to:pos})) throw new Error('Selection rejected');
          window.wordEditor.insertText(`SEMANTIC-${pass} tiếng Việt `);
        }
      }, {pages,pass});
      await page.evaluate(id => window.wordEditor.exportDocument(id), pass);
      const messages = await page.evaluate(id => window.bridgeMessages.filter(m => m.id === id), pass);
      expect(messages.find(m => m.type === 'exportError')).toBeUndefined();
      const raw = info.outputPath(`raw-${pass}.docx`), saved = info.outputPath(`saved-${pass}.docx`);
      writeFileSync(raw, Buffer.from(messages.filter(m => m.type === 'exportChunk').map(m => m.content).join(''), 'base64'));
      try { execFileSync('flutter', ['test','--no-pub','--reporter=expanded',
        '--dart-define=FULL_WORD_SAVE=true',
        `--dart-define=DOCX_SOURCE=${pass===1 ? source : info.outputPath('saved-1.docx')}`,
        `--dart-define=DOCX_EXPORT=${raw}`,`--dart-define=DOCX_RESULT=${saved}`,
        'tools/word_editor/tests/native_export_test.dart'], {cwd:resolve('../..'),timeout:120000,stdio:'pipe'});
      } catch (error) {
        writeFileSync(info.outputPath(`native-${pass}.log`), Buffer.concat([error.stdout ?? Buffer.alloc(0), error.stderr ?? Buffer.alloc(0)]));
        throw error;
      }
      opening = readFileSync(saved);
      // Inspect package contents independently, not only editor text/ZIP-open.
      const verification = JSON.parse(execFileSync('python3', ['tests/verify-preservation.py',source,saved,String(pages),String(pass)]));
      expect(verification.valid).toBe(true);
      await page.reload();
      await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
      const text = await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc.textContent);
      for (let n=1;n<=pass;n++) expect(text.split(`SEMANTIC-${n} tiếng Việt`).length-1).toBe(new Set([1,Math.ceil(pages/2),pages]).size);
      expect(text).toContain('Protected control content');
      const sample = {...stats,actualPages,pass,verification,metrics:JSON.parse(readFileSync(saved+'.metrics.json'))};
      await info.attach(`preservation-${pages}-${pass}`,{body:JSON.stringify(sample),contentType:'application/json'});
      console.log('PRESERVATION_SEMANTICS',JSON.stringify(sample));
    }
  });
}

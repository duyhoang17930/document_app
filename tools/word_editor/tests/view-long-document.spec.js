import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync, mkdirSync, copyFileSync } from 'node:fs';
import { resolve } from 'node:path';
test.use({ viewport:{width:390,height:700},hasTouch:true,isMobile:true });
test('49-page synthetic report: View → Edit at last page → native save → current PDF',async({page,context},info)=>{
  test.setTimeout(180000);
  const source=info.outputPath('source.docx');
  execFileSync('python3',['tests/long-save-fixture.py','49','rich',source]);
  await page.route('**/document.docx',route=>route.fulfill({body:readFileSync(source)}));
  await page.addInitScript(()=>{
    window.messages=[];window.WordBridge={postMessage:m=>window.messages.push(JSON.parse(m))};
  });
  await page.goto('/');
  await page.waitForFunction(()=>window.messages.some(m=>m.type==='ready'));
  expect(await page.evaluate(()=>window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length)).toBe(49);
  await page.evaluate(()=>window.wordEditor.goToPage(49,49));
  const before=await page.evaluate(()=>scrollY);
  await page.evaluate(()=>window.wordEditor.setEditing(50,true,1));
  expect(await page.evaluate(()=>scrollY)).toBeCloseTo(before,0);
  await page.evaluate(()=>{
    const active=window.wordEditor.editor.activeEditor;
    let at;
    active.state.doc.descendants((n,p)=>{if(n.isText&&n.text.includes('PAGE-049'))at=p;});
    active.commands.setTextSelection(at);
    window.wordEditor.insertText('CURRENT-PRINT-REVISION ');
  });
  await page.evaluate(()=>window.wordEditor.exportDocument(51));
  const messages=await page.evaluate(()=>window.messages.filter(m=>m.id===51));
  expect(messages.some(m=>m.type==='exportError')).toBe(false);
  expect(messages.some(m=>m.type==='exportDone')).toBe(true);
  const raw=info.outputPath('raw.docx'),saved=info.outputPath('saved.docx');
  writeFileSync(raw,Buffer.from(messages.filter(m=>m.type==='exportChunk').map(m=>m.content).join(''),'base64'));
  execFileSync('flutter',['test','--no-pub','--reporter=expanded',
    '--dart-define=FULL_WORD_SAVE=true',`--dart-define=DOCX_SOURCE=${source}`,
    `--dart-define=DOCX_EXPORT=${raw}`,`--dart-define=DOCX_RESULT=${saved}`,
    'tools/word_editor/tests/native_export_test.dart'],{cwd:resolve('../..'),timeout:120000});
  const bytes=readFileSync(saved);
  const print=await context.newPage();
  await print.route('**/document.docx',route=>route.fulfill({body:bytes}));
  await print.route('**/ink.json',route=>route.fulfill({json:{version:1,strokes:[]}}));
  await print.goto('/pdf.html');
  await print.waitForFunction(()=>window.pdfDimensions||window.pdfFailure);
  expect(await print.evaluate(()=>window.pdfFailure)).toBeUndefined();
  const dimensions=await print.evaluate(()=>window.pdfDimensions);
  expect(dimensions).toHaveLength(49);
  const pagesDirectory = info.outputPath('pdf-pages');
  mkdirSync(pagesDirectory, {recursive:true});
  for (let i=0;i<49;i++) {
    await print.evaluate(index=>window.wordPdf.page(index),i);
    await print.pdf({path:resolve(pagesDirectory,`page-${i+1}.pdf`),
      width:`${dimensions[i].width/96}in`,height:`${dimensions[i].height/96}in`,printBackground:true});
  }
  const pdf = info.outputPath('current-49-pages.pdf');
  execFileSync('flutter',['test','--no-pub','--reporter=expanded',
    `--dart-define=WORD_PDF_PAGES=${pagesDirectory}`,`--dart-define=WORD_PDF_OUTPUT=${pdf}`,
    '--dart-define=WORD_PDF_PAGE_COUNT=49','tools/word_editor/tests/pdf_merge_test.dart'],
    {cwd:resolve('../..'),timeout:120000});
  const text=execFileSync('pdftotext',[pdf,'-']).toString();
  expect(text).toContain('CURRENT-PRINT-REVISION');expect(text).toContain('PAGE-049');
  mkdirSync('/tmp/word-ui-ux',{recursive:true});
  copyFileSync(pdf,'/tmp/word-ui-ux/print-49-pages.pdf');
  await print.close();
  await page.unroute('**/document.docx');
  await page.route('**/document.docx',route=>route.fulfill({body:bytes}));
  await page.reload();
  await page.waitForFunction(()=>window.messages.some(m=>m.type==='ready'));
  expect(await page.evaluate(()=>window.wordEditor.editor.activeEditor.state.doc.textContent.includes('CURRENT-PRINT-REVISION'))).toBe(true);
  expect(await page.evaluate(()=>window.wordEditor.editor.activeEditor.options.documentMode)).toBe('viewing');
});

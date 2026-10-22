import {test,expect} from '@playwright/test';
import {execFileSync} from 'node:child_process';
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';

test('TOC tokens, duplicate commands and simple fields survive edit/save/reopen twice',async({page},info)=>{
  test.setTimeout(180000);
  const source=info.outputPath('source.docx');
  execFileSync('python3',['tests/toc-preservation-fixture.py',source]);
  let opening=readFileSync(source);
  await page.route('**/document.docx',r=>r.fulfill({body:opening}));
  await page.addInitScript(()=>{window.bridgeMessages=[];window.WordBridge={postMessage:s=>window.bridgeMessages.push(JSON.parse(s))};});
  await page.goto('/?mode=editing');
  await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
  for(const pass of [1,2]) {
    await page.evaluate(pass=>{
      const main=window.wordEditor.editor.activeEditor, active=main.presentationEditor?.getActiveEditor?.()??main;
      const positions=[];
      active.state.doc.descendants((node,pos)=>{if(node.isText&&node.text.includes('EDIT-TARGET-'))positions.push(pos);});
      if(positions.length!==3)throw new Error('Missing marker positions');
      for(const pos of positions.reverse()) {
        if(!active.commands.setTextSelection({from:pos,to:pos}))throw new Error('Selection rejected');
        window.wordEditor.insertText(`TOC-EDIT-${pass} `);
      }
    },pass);
    await page.evaluate(id=>window.wordEditor.exportDocument(id),pass);
    const messages=await page.evaluate(id=>window.bridgeMessages.filter(m=>m.id===id),pass);
    expect(messages.find(m=>m.type==='exportError')).toBeUndefined();
    const raw=info.outputPath(`raw-${pass}.docx`),saved=info.outputPath(`saved-${pass}.docx`);
    writeFileSync(raw,Buffer.from(messages.filter(m=>m.type==='exportChunk').map(m=>m.content).join(''),'base64'));
    execFileSync('flutter',['test','--no-pub','--reporter=expanded','--dart-define=FULL_WORD_SAVE=true',
      `--dart-define=DOCX_SOURCE=${pass===1?source:info.outputPath('saved-1.docx')}`,
      `--dart-define=DOCX_EXPORT=${raw}`,`--dart-define=DOCX_RESULT=${saved}`,
      'tools/word_editor/tests/native_export_test.dart'],{cwd:resolve('../..'),timeout:120000});
    const verification=JSON.parse(execFileSync('python3',['tests/verify-toc.py',source,saved,String(pass)]));
    expect(verification.fields).toBe(4);
    expect(verification.valid).toBe(true);
    opening=readFileSync(saved);await page.reload();
    await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
  }
  // A real instruction change must not silently reuse the imported tokens.
  await page.evaluate(()=>{
    const main=window.wordEditor.editor.activeEditor,active=main.presentationEditor?.getActiveEditor?.()??main;
    let target;
    active.state.doc.descendants((node,pos)=>{if(!target&&node.type.name==='tableOfContents')target={node,pos};});
    if(!target)throw new Error('Missing TOC');
    active.view.dispatch(active.state.tr.setNodeMarkup(target.pos,undefined,{...target.node.attrs,instruction:'TOC \\o "1-2" \\h'}));
  });
  await page.evaluate(()=>window.wordEditor.exportDocument(3));
  const chunks=await page.evaluate(()=>window.bridgeMessages.filter(m=>m.id===3&&m.type==='exportChunk').map(m=>m.content));
  const changed=info.outputPath('changed.docx');writeFileSync(changed,Buffer.from(chunks.join(''),'base64'));
  const changedCheck=JSON.parse(execFileSync('python3',['tests/verify-toc.py','--changed',changed]));
  expect(changedCheck.instructionChanged).toBe(true);
});

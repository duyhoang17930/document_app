import {test, expect} from '@playwright/test';
import {execFileSync} from 'node:child_process';
import {readFileSync, writeFileSync} from 'node:fs';
import {resolve, basename} from 'node:path';
for (const [pages,kind] of [[1,'text'],[20,'text'],[21,'text'],[50,'text'],[100,'text'],[50,'rich'],[100,'rich'],[50,'sections'],[100,'review']]) {
 test(`${pages} pages ${kind}: edit beginning/middle/end, export twice and reopen`, async ({page},info)=>{
  test.setTimeout(240000);
  const source=info.outputPath('source.docx');
  const stats=JSON.parse(execFileSync('python3',['tests/long-save-fixture.py',String(pages),kind,source]).toString());
  if(process.env.WORD_SAVE_BASELINE_ASSETS) await page.route('**/*',route=>{
   const name=basename(new URL(route.request().url()).pathname)||'index.html';
   if(!/\.(js|css|html|woff2)$/.test(name)) return route.fallback();
   try{return route.fulfill({body:readFileSync(resolve(process.env.WORD_SAVE_BASELINE_ASSETS,name)),contentType:name.endsWith('.js')?'application/javascript':name.endsWith('.css')?'text/css':undefined});}catch{return route.fallback();}
  });
  let opening=readFileSync(source);
  await page.route('**/document.docx',route=>route.fulfill({body:opening}));
  await page.addInitScript(()=>{window.bridgeMessages=[];window.WordBridge={postMessage:m=>window.bridgeMessages.push(JSON.parse(m))};});
  await page.goto('/?mode=editing');
  await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
  const actualPages=await page.evaluate(()=>window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length);
  expect(actualPages).toBe(pages);
  for(const pass of [1,2]) {
   await page.evaluate(({pages,pass})=>{
    const main=window.wordEditor.editor.activeEditor; const active=main.presentationEditor?.getActiveEditor?.()??main;
    const targets=[...new Set([1,Math.ceil(pages/2),pages])];
    const positions=[];
    active.state.doc.descendants((node,pos)=>{if(node.isText&&targets.some(p=>node.text.includes(`PAGE-${String(p).padStart(3,'0')}`)))positions.push(pos);});
    if(positions.length!==targets.length)throw new Error('missing page marker');
  for(const pos of positions.reverse()){if(!active.commands.setTextSelection({from:pos,to:pos}))throw new Error('selection rejected');window.wordEditor.insertText(`EDIT-${pass} 😀 `);}
   },{pages,pass});
   const started=Date.now();
   await page.evaluate(id=>window.wordEditor.exportDocument(id),pass);
   const messages=await page.evaluate(id=>window.bridgeMessages.filter(m=>m.id===id),pass);
   expect(messages.find(m=>m.type==='exportError')).toBeUndefined();
   const raw=info.outputPath(`raw-${pass}.docx`),saved=info.outputPath(`saved-${pass}.docx`);
   writeFileSync(raw,Buffer.from(messages.filter(m=>m.type==='exportChunk').map(m=>m.content).join(''),'base64'));
   const nativeStart=Date.now();
   execFileSync('flutter',['test','--no-pub','--reporter=expanded','--dart-define=FULL_WORD_SAVE=true','--dart-define=DOCX_REVIEW_TRACKING=false',`--dart-define=DOCX_SOURCE=${pass===1?source:info.outputPath('saved-1.docx')}`,`--dart-define=DOCX_EXPORT=${raw}`,`--dart-define=DOCX_RESULT=${saved}`,'tools/word_editor/tests/native_export_test.dart'],{cwd:process.env.WORD_SAVE_NATIVE_ROOT||resolve('../..'),timeout:120000});
   const sample={...stats,actualPages,pass,browserMs:nativeStart-started,nativeProcessMs:Date.now()-nativeStart,metrics:messages.find(m=>m.type==='exportMetrics'),nativePipeline:JSON.parse(readFileSync(saved+'.timing.json'))};
   console.log('LONG_SAVE',JSON.stringify(sample));
   await info.attach(`metrics-${pass}`,{body:JSON.stringify(sample),contentType:'application/json'});
   opening=readFileSync(saved); await page.reload();
   await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
   const text=await page.evaluate(()=>window.wordEditor.editor.activeEditor.state.doc.textContent);
   expect(text.split(`EDIT-${pass} 😀`).length-1).toBe(new Set([1,Math.ceil(pages/2),pages]).size);
  }
 });
}

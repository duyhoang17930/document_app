// Opt-in local diagnostics. Never emits document text, comments or XML.
import {chromium} from '@playwright/test';
import {writeFileSync} from 'node:fs';
const [url, script, passText, errorPath] = process.argv.slice(2);
const browser = await chromium.launch({headless:true});
let phase='open';
try {
  const page = await browser.newPage();
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = {postMessage:s => window.bridgeMessages.push(JSON.parse(s))};
  });
  await page.goto(url);
  await page.waitForFunction(() => window.bridgeMessages.some(m=>m.type==='ready'),null,{timeout:90000});
  await page.evaluate(() => document.fonts.ready);
  phase='edit';
  const actualPages = await page.evaluate(() => window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length);
  const modelStats=await page.evaluate(() => {
    const main=window.wordEditor.editor.activeEditor;
    const active=main.presentationEditor?.getActiveEditor?.()??main;
    const types={},tocs=[];
    active.state.doc.descendants(node=>{
      types[node.type.name]=(types[node.type.name]??0)+1;
      if(node.type.name==='tableOfContents')tocs.push({instructionLength:node.attrs?.instruction?.length,children:node.childCount});
    });
    return {types,tocs};
  });
  const pass = Number(passText);
  const selected = pass===0 ? 0 : await page.evaluate(pass => {
    const main = window.wordEditor.editor.activeEditor;
    const active = main.presentationEditor?.getActiveEditor?.() ?? main;
    const positions = [];
    active.state.doc.descendants((node,pos) => {
      if(node.isText && node.text.trim().length > 0) positions.push(pos);
    });
    if(positions.length<3) throw new Error('Not enough ordinary text positions');
    const targets = [positions[0],positions[Math.floor(positions.length/2)],positions.at(-1)];
    for(let index=targets.length-1;index>=0;index--) {
      const pos=targets[index];
      if(!active.commands.setTextSelection({from:pos,to:pos})) throw new Error('Selection rejected');
      window.wordEditor.insertText(`DOCX-LOCAL-${pass}-${index} `);
    }
    return targets.length;
  },pass);
  const started=Date.now();
  phase='export';
  await page.evaluate(script => {(0,eval)(script);},script);
  await page.waitForFunction(() => window.bridgeMessages.some(m=>m.type==='exportSettled'),null,{timeout:150000});
  const messages=await page.evaluate(() => window.bridgeMessages.filter(m=>['exportDone','exportError','exportPhase','exportSettled','exportMetrics','changed'].includes(m.type)));
  console.log(JSON.stringify({actualPages,modelStats,selected,browserMs:Date.now()-started,messages}));
} catch(error) {
  // Keep error messages out of stdout/stderr; the Dart caller retains safe phase diagnostics.
  if(errorPath) writeFileSync(errorPath,`${phase}\n${error.message}\n${error.stack}`,{mode:0o600});
  console.error(JSON.stringify({privateBrowserPhase:phase,errorType:error.constructor.name}));
  process.exitCode=1;
} finally {await browser.close();}

import {chromium} from '@playwright/test';
const [url,script,passText]=process.argv.slice(2);
const pass=Number(passText),browser=await chromium.launch({headless:true});
try {
 const page=await browser.newPage();
 await page.addInitScript(()=>{window.bridgeMessages=[];window.WordBridge={postMessage:s=>window.bridgeMessages.push(JSON.parse(s))};});
 await page.goto(url);
 await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'),{timeout:60000});
 await page.evaluate(()=>document.fonts.ready);
 const before=await page.evaluate(()=>window.wordEditor.editor.activeEditor.state.doc.textContent);
 if(pass===2&&!before.includes('PDFWORD-EDIT-1'))throw new Error('first edit lost on reopen');
 await page.evaluate(pass=>{
   const main=window.wordEditor.editor.activeEditor, editor=main.presentationEditor?.getActiveEditor?.()??main;
   let first;
   editor.state.doc.descendants((node,pos)=>{if(first===undefined&&node.isText)first=pos;});
   if(first===undefined)throw new Error('DOCX has no editable text node');
   if(!editor.commands.setTextSelection({from:first,to:first}))throw new Error('text selection rejected');
   window.wordEditor.insertText(`PDFWORD-EDIT-${pass} `);
 },pass);
 await page.evaluate(script=>{(0,eval)(script);},script);
 await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='exportSettled'),{timeout:120000});
 console.log(JSON.stringify({messages:await page.evaluate(()=>window.bridgeMessages.filter(m=>['exportDone','exportError','exportPhase','exportSettled','exportMetrics','changed'].includes(m.type)))}));
} finally {await browser.close();}

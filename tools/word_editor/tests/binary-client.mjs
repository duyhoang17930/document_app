// Driven by Flutter integration tests. No user documents or bridge payload
// bytes are printed. Chromium talks to the production Dart loopback server.
import {chromium} from '@playwright/test';
const [url,script,pagesText,passText]=process.argv.slice(2);
const browser=await chromium.launch({headless:true});
try {
 const page=await browser.newPage();
 await page.addInitScript(()=>{window.bridgeMessages=[];window.WordBridge={postMessage:s=>window.bridgeMessages.push(JSON.parse(s))};});
 await page.goto(url);
 await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'),{timeout:60000});
 await page.evaluate(()=>document.fonts.ready);
 const pages=Number(pagesText),pass=Number(passText);
 const actualPages=await page.evaluate(()=>window.wordEditor.editor.activeEditor.presentationEditor.getLayoutSnapshot().layout.pages.length);
 if(actualPages!==pages) throw new Error(`pages expected=${pages} actual=${actualPages}`);
 const before=await page.evaluate(()=>window.wordEditor.editor.activeEditor.state.doc.textContent);
 if(pass===2&&!before.includes('EDIT-1 😀'))throw new Error('reopen lost first edit');
 await page.evaluate(({pages,pass})=>{
  const main=window.wordEditor.editor.activeEditor,active=main.presentationEditor?.getActiveEditor?.()??main;
  const targets=[...new Set([1,Math.ceil(pages/2),pages])],positions=[];
  active.state.doc.descendants((node,pos)=>{if(node.isText&&targets.some(p=>node.text.includes(`PAGE-${String(p).padStart(3,'0')}`)))positions.push(pos);});
  if(positions.length!==targets.length)throw new Error('missing page marker');
  for(const pos of positions.reverse()){if(!active.commands.setTextSelection({from:pos,to:pos}))throw new Error('selection rejected');window.wordEditor.insertText(`EDIT-${pass} 😀 `);}
 },{pages,pass});
 const start=Date.now();
 await page.evaluate(script=>{(0,eval)(script);},script);
 await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='exportSettled'),{timeout:120000});
 const messages=await page.evaluate(()=>window.bridgeMessages.filter(m=>['exportDone','exportError','exportPhase','exportSettled','exportMetrics','changed'].includes(m.type)));
 const cdp=await page.context().newCDPSession(page), heap=await cdp.send('Runtime.getHeapUsage');
 console.log(JSON.stringify({browserVersion:browser.version(),actualPages,browserMs:Date.now()-start,heapUsed:heap.usedSize,messages}));
} finally {await browser.close();}

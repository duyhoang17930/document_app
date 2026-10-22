import {test,expect} from '@playwright/test';
test('export exception refuses original-byte fallback and keeps editable unsaved content for retry',async({page})=>{
 await page.addInitScript(()=>{window.bridgeMessages=[];window.WordBridge={postMessage:s=>window.bridgeMessages.push(JSON.parse(s))};});
 await page.goto('/?mode=editing');
 await page.waitForFunction(()=>window.bridgeMessages.some(m=>m.type==='ready'));
 await page.evaluate(()=>{
  window.wordEditor.insertText('UNSAVED Tiếng Việt 😀 ');
  const primary=window.wordEditor.editor.activeEditor;
  (primary.presentationEditor?.getActiveEditor?.()??primary).view.focus();
  window.focusBeforeFailure=document.activeElement;
  const converter=window.wordEditor.editor.activeEditor.converter;
  window.originalConverterExport=converter.exportToDocx;
  converter.exportToDocx=()=>{throw new Error('synthetic serialize failure');};
 });
 await page.evaluate(()=>window.wordEditor.exportDocument(81));
 let messages=await page.evaluate(()=>window.bridgeMessages);
 expect(messages.some(m=>m.id===81&&m.type==='exportError')).toBe(true);
 expect(messages.some(m=>m.id===81&&m.type==='exportDone')).toBe(false);
 expect(messages.some(m=>m.type==='error')).toBe(false);
 await expect(page.locator('#editor')).toContainText('UNSAVED Tiếng Việt 😀');
 await expect(page.locator('#status')).toBeHidden();
 expect(await page.evaluate(()=>document.activeElement===window.focusBeforeFailure)).toBe(true);
 await page.evaluate(()=>{
  window.wordEditor.editor.activeEditor.converter.exportToDocx=window.originalConverterExport;
  window.wordEditor.insertText('Retry ');
 });
 await page.evaluate(()=>window.wordEditor.exportDocument(82));
 messages=await page.evaluate(()=>window.bridgeMessages);
 expect(messages.some(m=>m.id===82&&m.type==='exportDone')).toBe(true);
 expect(messages.some(m=>m.id===82&&m.type==='exportError')).toBe(false);
 await expect(page.locator('#editor')).toContainText('Retry');
});

import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';

test.use({ viewport: { width: 390, height: 700 }, hasTouch: true, isMobile: true });

test('finished drawing becomes a real image node, with undo/redo and DOCX anchor', async ({ page }, testInfo) => {
  test.setTimeout(120000);
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && m.anchors.length));
  const result = await page.evaluate(async () => {
    const anchors = window.bridgeMessages.filter(m => m.type === 'drawingLayout').at(-1).anchors;
    const paragraph = anchors[1].id;
    await window.wordEditor.mediaAction(920, 'insertImage', {
      src: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      width: 80, height: 40, left: 37, top: 14, paragraph, drawingObjectId: 'InkObjectTest', alt: 'Drawing',
    });
    return window.bridgeMessages.find(m => m.type === 'mediaResult' && m.id === 920)?.success;
  });
  expect(result).toBe(true);
  await expect(page.locator('#editor img')).toHaveCount(2);
  const selected = await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    return active.state.selection.node?.attrs.rId;
  });
  expect(selected).toBe('rIdInkObjectTest');
  await page.evaluate(() => window.wordEditor.undo());
  await expect(page.locator('#editor img')).toHaveCount(1);
  await page.evaluate(() => window.wordEditor.redo());
  await expect(page.locator('#editor img')).toHaveCount(2);
  await page.evaluate(() => window.wordEditor.exportDocument(921));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 921));
  const chunks = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 921).map(m => m.content));
  const path = testInfo.outputPath('drawing-object.docx');
  writeFileSync(path, Buffer.from(chunks.join(''), 'base64'));
  const info = JSON.parse(execFileSync('python3', ['-c',
    'import json,sys,zipfile,xml.etree.ElementTree as E; z=zipfile.ZipFile(sys.argv[1]); d=E.fromstring(z.read("word/document.xml")); ns={"wp":"http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"}; a=d.find(".//wp:anchor",ns); print(json.dumps({"x":a.find("wp:positionH/wp:posOffset",ns).text,"y":a.find("wp:positionV/wp:posOffset",ns).text}))', path]).toString());
  expect(Number(info.x)).toBe(37 * 9525);
  expect(Number(info.y)).toBe(14 * 9525);
  // Exercise the Android Dart preservation/validation path as well as the
  // browser exporter, then reopen and save using the saved file as source.
  let source = resolve('tests/fixture.docx');
  for (let pass = 0; pass < 2; pass++) {
    const raw = pass === 0 ? path : testInfo.outputPath('drawing-reopened-raw.docx');
    if (pass) {
      await page.evaluate(() => window.wordEditor.exportDocument(922));
      await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 922));
      const again = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 922).map(m => m.content));
      writeFileSync(raw, Buffer.from(again.join(''), 'base64'));
    }
    const saved = testInfo.outputPath(`drawing-saved-${pass}.docx`);
    execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded',
      `--dart-define=DOCX_SOURCE=${source}`, `--dart-define=DOCX_EXPORT=${raw}`,
      `--dart-define=DOCX_RESULT=${saved}`, 'tools/word_editor/tests/native_export_test.dart'],
    { cwd: resolve('../..'), timeout: 60000 });
    source = saved;
    const bytes = readFileSync(saved);
    await page.route('**/document.docx', route => route.fulfill({ body: bytes }));
    await page.reload();
    await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'ready'));
    await expect(page.locator('#editor img')).toHaveCount(2);
    await page.unroute('**/document.docx');
  }
});

test('finished ink is inside the Word page and scrolls before a bridge/frame update', async ({ page }) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && m.anchors.length));
  const text = page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last();
  const box = await text.boundingBox();
  const anchor = await page.evaluate(top => {
    const anchors = window.bridgeMessages.filter(m => m.type === 'drawingLayout').at(-1).anchors;
    return anchors.reduce((a, b) => Math.abs(a.top - top) < Math.abs(b.top - top) ? a : b);
  }, box.y);
  await page.evaluate(anchor => window.wordEditor.setDrawingInk({ version: 1, strokes: [{
    paragraph: anchor.id, color: 0xffff0000, width: 4, points: [[5, 5], [45, 15]],
  }] }), anchor);
  const path = page.locator('[data-page-number]').first().locator('svg[data-document-ink] path');
  await expect(path).toHaveCount(1);
  const initial = await path.boundingBox();
  expect(Math.abs(initial.x - (anchor.left + 5 * anchor.scale))).toBeLessThan(2);
  // Capture in the same JS task as scrolling. No requestAnimationFrame or
  // Flutter message can run between changing scrollTop and measuring the ink.
  const moved = await page.evaluate(() => {
    window.WordBridge.postMessage = () => {};
    const ink = document.querySelector('svg[data-document-ink] path');
    const text = document.querySelector('[data-page-number]');
    const before = { ink: ink.getBoundingClientRect().top, paper: text.getBoundingClientRect().top };
    window.scrollBy(0, 80);
    return { ink: ink.getBoundingClientRect().top - before.ink,
      paper: text.getBoundingClientRect().top - before.paper };
  });
  expect(Math.abs(moved.paper)).toBeGreaterThan(10);
  expect(moved.ink).toBeCloseTo(moved.paper, 4);
  await page.evaluate(() => window.wordEditor.editor.activeEditor.presentationEditor.setZoom(0.65));
  await expect.poll(async () => (await path.boundingBox())?.width).toBeGreaterThan(initial.width);
  await page.evaluate(() => window.wordEditor.setDrawingInk({ version: 1, strokes: [] }));
  await expect(path).toHaveCount(0);
});

test('drawing origins follow painted paragraphs through scroll and resize', async ({ page }) => {
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && m.anchors.length));
  const text = page.locator('[data-page-number]').first().getByText('Editable body text', { exact: true }).last();
  const origins = () => page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'drawingLayout').at(-1).anchors);
  const box = await text.boundingBox();
  const initial = await origins();
  const anchor = initial.reduce((a, b) => Math.abs(a.top - box.y) < Math.abs(b.top - box.y) ? a : b);
  expect(Math.abs(anchor.top - box.y)).toBeLessThan(8);
  expect(anchor.scale).toBeGreaterThan(0);
  await page.evaluate(() => window.scrollBy(0, 80));
  await expect.poll(async () => (await origins()).find(a => a.id === anchor.id)?.top).not.toBe(anchor.top);
  const scrolled = (await origins()).find(a => a.id === anchor.id);
  const movedBox = await text.boundingBox();
  expect(Math.abs((scrolled.top - anchor.top) - (movedBox.y - box.y))).toBeLessThan(2);
  await page.setViewportSize({ width: 600, height: 700 });
  await expect.poll(async () => (await origins()).find(a => a.id === anchor.id)?.scale).not.toBe(anchor.scale);
  const resized = (await origins()).find(a => a.id === anchor.id);
  expect(resized.scale).toBeGreaterThan(anchor.scale);
  expect(Math.abs(resized.top - (await text.boundingBox()).y)).toBeLessThan(8);
});

test('native paragraph identities survive the real mobile import/export bridge', async ({ page }, testInfo) => {
  test.setTimeout(120000);
  const prepared = testInfo.outputPath('prepared.docx');
  const raw = testInfo.outputPath('raw.docx');
  const result = testInfo.outputPath('result.docx');
  function native(args) {
    execFileSync('flutter', ['test', '--no-pub', '--reporter=expanded', ...args,
      'tools/word_editor/tests/drawing_bridge_test.dart'], { cwd: resolve('../..'), timeout: 60000 });
  }
  native([`--dart-define=INK_SOURCE=${resolve('tests/fixture.docx')}`, `--dart-define=INK_OUTPUT=${prepared}`]);
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(prepared) }));
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && m.anchors.some(a => a.id === '00000002')));
  // A supported paragraph deletion must not be rejected as unknown XML just
  // because the source now carries identities used by drawing anchors.
  await page.evaluate(() => {
    const primary = window.wordEditor.editor.activeEditor;
    const active = primary.presentationEditor?.getActiveEditor?.() ?? primary;
    active.view.dispatch(active.state.tr.delete(0, active.state.doc.firstChild.nodeSize));
  });
  await page.evaluate(() => window.wordEditor.exportDocument(901));
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'exportDone' && m.id === 901));
  const chunks = await page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'exportChunk' && m.id === 901).map(m => m.content));
  writeFileSync(raw, Buffer.from(chunks.join(''), 'base64'));
  native([`--dart-define=INK_SOURCE=${prepared}`, `--dart-define=INK_RAW=${raw}`, `--dart-define=INK_OUTPUT=${result}`]);
  const ids = execFileSync('python3', ['-c',
    'import sys,zipfile,xml.etree.ElementTree as E; d=E.fromstring(zipfile.ZipFile(sys.argv[1]).read("word/document.xml")); print(" ".join(p.get("{http://schemas.microsoft.com/office/word/2010/wordml}paraId", "missing") for p in d.iter("{http://schemas.openxmlformats.org/wordprocessingml/2006/main}p")))', result]).toString();
  expect(ids).toContain('00000002');
  expect(ids).not.toContain('missing');
});

test('independent ink uses real pages and character fragments through zoom and keyboard viewport resize', async ({ page }) => {
  const threePages = execFileSync('python3', ['-c', `
import io,zipfile,sys
source=zipfile.ZipFile('tests/fixture.docx'); out=io.BytesIO()
with zipfile.ZipFile(out,'w') as z:
 for name in source.namelist():
  data=source.read(name)
  if name=='word/document.xml':
   data=data.decode().replace('<w:sectPr>', '<w:p><w:r><w:br w:type="page"/></w:r></w:p><w:p><w:r><w:t>Third page ink</w:t></w:r></w:p><w:p><w:r><w:t>'+('Long paragraph fragment. '*500)+'</w:t></w:r></w:p><w:sectPr>').encode()
  z.writestr(name,data)
sys.stdout.buffer.write(out.getvalue())
`]);
  await page.route('**/document.docx', route => route.fulfill({ body: threePages }));
  await page.addInitScript(() => {
    window.bridgeMessages = [];
    window.WordBridge = { postMessage: data => window.bridgeMessages.push(JSON.parse(data)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.bridgeMessages.some(m => m.type === 'drawingLayout' && new Set(m.anchors.map(a => a.page)).size >= 3));
  const origins = () => page.evaluate(() => window.bridgeMessages.filter(m => m.type === 'drawingLayout').at(-1).anchors);
  const initial = await origins();
  const owners = [0, 1, 2].map(n => initial.find(a => a.page === n));
  expect(owners.every(Boolean)).toBe(true);
  // The long paragraph really spans pages; this is engine pagination, not
  // fabricated page indices in a Flutter fallback.
  const fragments = initial.filter(a => initial.some(b => b.id === a.id && b.page !== a.page));
  expect(fragments.length).toBeGreaterThan(1);
  expect(fragments.some(a => a.position > 0)).toBe(true);
  const ink = { version: 1, strokes: owners.map((a, i) => ({ id: `ink-${i}`,
    paragraph: a.id, position: a.position, color: 0xffff0000, width: 4, points: [[5, 5], [45, 15]],
  })) };
  await page.evaluate(ink => window.wordEditor.setDrawingInk(ink), ink);
  await expect(page.locator('svg[data-document-ink] path')).toHaveCount(3);
  for (let i = 0; i < 3; i++) {
    await expect(page.locator('[data-page-number]').nth(i).locator('svg[data-document-ink] path')).toHaveCount(1);
  }
  const assertPlacement = async () => {
    const latest = await origins();
    for (let i = 0; i < 3; i++) {
      const s = ink.strokes[i];
      const a = latest.find(a => a.id === s.paragraph && a.position === s.position);
      const path = page.locator('[data-page-number]').nth(a.page).locator('svg[data-document-ink] path');
      const box = await path.boundingBox();
      expect(Math.abs(box.x - a.left - 5 * a.scale)).toBeLessThan(2);
      expect(Math.abs(box.y - a.top - 5 * a.scale)).toBeLessThan(2);
    }
  };
  await assertPlacement();
  await page.evaluate(() => window.wordEditor.editor.activeEditor.presentationEditor.setZoom(0.65));
  await expect.poll(async () => (await origins())[0].scale).not.toBe(initial[0].scale);
  await assertPlacement();
  await page.setViewportSize({ width: 390, height: 410 });
  await page.evaluate(() => window.scrollBy(0, 180));
  await expect.poll(async () => (await origins())[0].top).not.toBe(initial[0].top);
  await assertPlacement();
  // A mutation on page 2 does not alter page 1/3 paint geometry.
  const before = await page.locator('svg[data-document-ink] path').evaluateAll(nodes => nodes.map(n => n.getAttribute('d')));
  ink.strokes[1].points = [[15, 10], [95, 30]];
  await page.evaluate(ink => window.wordEditor.setDrawingInk(ink), ink);
  await expect.poll(() => page.locator('svg[data-document-ink] path').nth(1).getAttribute('d')).not.toBe(before[1]);
  const after = await page.locator('svg[data-document-ink] path').evaluateAll(nodes => nodes.map(n => n.getAttribute('d')));
  expect(after[0]).toBe(before[0]); expect(after[2]).toBe(before[2]);
});

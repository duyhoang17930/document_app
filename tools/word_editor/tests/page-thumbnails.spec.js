import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';

test.use({ viewport: { width: 390, height: 600 }, isMobile: true, hasTouch: true });

test('real thumbnails include images and tables without moving or editing the live document', async ({ page }, info) => {
  const fixture = info.outputPath('rich-pages.docx');
  execFileSync('python3', ['tests/long-save-fixture.py', '3', 'media', fixture]);
  // Use solid colors: downsampling random RGB noise correctly turns it gray.
  execFileSync('python3', ['-c', `
from zipfile import ZipFile
import struct,zlib,sys
path=sys.argv[1]
with ZipFile(path) as z: parts={n:z.read(n) for n in z.namelist()}
def chunk(tag,data): return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
png=b'\\x89PNG\\r\\n\\x1a\\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',32,32,8,2,0,0,0))+chunk(b'IDAT',zlib.compress((b'\\0'+bytes([30,100,230])*32)*32))+chunk(b'IEND',b'')
for n in parts:
 if n.startswith('word/media/photo-'): parts[n]=png
with ZipFile(path,'w') as z:
 for n,data in parts.items(): z.writestr(n,data)
`, fixture]);
  await page.route('**/document.docx', route => route.fulfill({ body: readFileSync(fixture) }));
  await page.addInitScript(() => {
    window.messages = [];
    window.WordBridge = { postMessage: m => window.messages.push(JSON.parse(m)) };
  });
  await page.goto('/?mode=editing');
  await page.waitForFunction(() => window.messages.some(m => m.type === 'ready'));
  await page.evaluate(async () => {
    await window.wordEditor.goToPage(20, 2);
    window.liveDoc = window.wordEditor.editor.activeEditor.state.doc;
    window.liveScroll = scrollY;
    window.wordEditor.setPagePreviewsEnabled(true);
  });
  await page.waitForFunction(() => window.messages.filter(m => m.type === 'pageThumbnail').length === 3);
  const thumbnails = await page.evaluate(() => window.messages.filter(m => m.type === 'pageThumbnail'));
  expect(thumbnails.map(p => p.page)).toEqual([1, 2, 3]);
  for (const thumbnail of thumbnails) {
    writeFileSync(info.outputPath(`page-${thumbnail.page}.png`), Buffer.from(thumbnail.content, 'base64'));
  }
  const colors = await page.evaluate(async content => {
    const image = new Image(); image.src = `data:image/png;base64,${content}`; await image.decode();
    const canvas = document.createElement('canvas'); canvas.width = image.width; canvas.height = image.height;
    const ctx = canvas.getContext('2d'); ctx.drawImage(image, 0, 0);
    const data = ctx.getImageData(0, 0, image.width, image.height).data;
    let colored = 0, dark = 0;
    for (let i = 0; i < data.length; i += 4) {
      const [r, g, b] = data.slice(i, i + 3);
      if (Math.max(r, g, b) - Math.min(r, g, b) > 25) colored++;
      if (r < 130 && g < 130 && b < 130) dark++;
    }
    return { width: image.width, colored, dark };
  }, thumbnails[0].content);
  expect(colors.width).toBe(144);
  expect(colors.colored).toBeGreaterThan(100);
  expect(colors.dark).toBeGreaterThan(50);
  expect(await page.evaluate(() => window.wordEditor.editor.activeEditor.state.doc === window.liveDoc)).toBe(true);
  expect(await page.evaluate(() => scrollY)).toBeCloseTo(await page.evaluate(() => window.liveScroll), 0);
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'error'))).toEqual([]);
  // A new snapshot must include unsaved edits rather than the original DOCX.
  await page.evaluate(() => {
    const active = window.wordEditor.editor.activeEditor;
    active.commands.insertContentAt(1, 'UNSAVED THUMBNAIL CONTENT ');
    window.wordEditor.pagePreviews();
  });
  await expect.poll(() => page.evaluate(() => window.messages.filter(m => m.type === 'pageThumbnail').length)).toBe(6);
  const updated = await page.evaluate(() => window.messages.filter(m => m.type === 'pageThumbnail' && m.page === 1).at(-1).content);
  expect(updated).not.toBe(thumbnails[0].content);
  await page.evaluate(() => window.wordEditor.setPagePreviewsEnabled(false));
  await expect(page.locator('#word-thumbnail-renderer')).toHaveCount(0);
  await page.waitForTimeout(150);
  expect(await page.evaluate(() => window.messages.filter(m => m.type === 'error'))).toEqual([]);
});

import { test, expect } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';

const fixture = () => execFileSync('python3', ['-c', String.raw`
from zipfile import ZipFile,ZIP_DEFLATED
from io import BytesIO
from lxml import etree as E
import sys,zlib,struct,binascii
with ZipFile('tests/fixture.docx') as z: parts={n:z.read(n) for n in z.namelist()}
w='http://schemas.openxmlformats.org/wordprocessingml/2006/main'; x='http://schemas.microsoft.com/office/word/2010/wordml'
root=E.fromstring(parts['word/document.xml']);ps=root.findall('.//{'+w+'}p')

for i,p in enumerate(ps): p.set('{'+x+'}paraId',format(i+100,'08X'))
ps[0].set('{'+x+'}paraId','AABB0001')
for p in ps:
 if 'Second page content' in ''.join(p.itertext()):p.set('{'+x+'}paraId','AABB0002')
body=root.find('{'+w+'}body');sec=body.find('{'+w+'}sectPr')
p=E.fromstring('<w:p xmlns:w="'+w+'" xmlns:w14="'+x+'" w14:paraId="AABB0003"><w:pPr><w:pageBreakBefore/></w:pPr><w:r><w:t>Trang cuối: Tiếng Việt – Đặng Thị Ánh &amp; Ω</w:t></w:r></w:p>')
body.insert(list(body).index(sec),p)
review=E.fromstring('<w:p xmlns:w="'+w+'"><w:ins w:id="91" w:author="Synthetic" w:date="2026-10-18T00:00:00Z"><w:r><w:t>PDF-INSERTED</w:t></w:r></w:ins><w:del w:id="92" w:author="Synthetic" w:date="2026-10-18T00:00:00Z"><w:r><w:delText>PDF-DELETED</w:delText></w:r></w:del></w:p>')
body.insert(1,review)
for n in range(2):
 item=E.fromstring('<w:p xmlns:w="'+w+'"><w:pPr><w:numPr><w:ilvl w:val="0"/><w:numId w:val="77"/></w:numPr></w:pPr><w:r><w:t>LIST-ITEM-'+str(n+1)+'</w:t></w:r></w:p>')
 body.insert(2+n,item)
parts['word/numbering.xml']=('<w:numbering xmlns:w="'+w+'"><w:abstractNum w:abstractNumId="77"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum><w:num w:numId="77"><w:abstractNumId w:val="77"/></w:num></w:numbering>').encode()
rels=E.fromstring(parts['word/_rels/document.xml.rels'])
E.SubElement(rels,'{http://schemas.openxmlformats.org/package/2006/relationships}Relationship',Id='pdf-numbering',Type='http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering',Target='numbering.xml')
parts['word/_rels/document.xml.rels']=E.tostring(rels)
types=E.fromstring(parts['[Content_Types].xml'])
E.SubElement(types,'{http://schemas.openxmlformats.org/package/2006/content-types}Override',PartName='/word/numbering.xml',ContentType='application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml')
parts['[Content_Types].xml']=E.tostring(types)
parts['word/document.xml']=E.tostring(root)
def chunk(t,d):return struct.pack('>I',len(d))+t+d+struct.pack('>I',binascii.crc32(t+d)&0xffffffff)
parts['word/media/image1.png']=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',32,24,8,2,0,0,0))+chunk(b'IDAT',zlib.compress((b'\x00'+b'\xff\x80\x00'*32)*24))+chunk(b'IEND',b'')
out=BytesIO()
with ZipFile(out,'w',ZIP_DEFLATED) as z:
 for n,d in parts.items():z.writestr(n,d)
sys.stdout.buffer.write(out.getvalue())
`]);

test('offline prototype prints all three pages with text, image, table and vector ink', async ({ page }, info) => {
  test.setTimeout(120000);
  const bytes = fixture();
  const ink = { version: 1, strokes: [1, 2, 3].map(i => ({ id: `ink${i}`,
    paragraph: `AABB000${i}`, position: 0, width: 4,
    color: i === 1 ? 0xffff0000 : i === 2 ? 0xff0000ff : 0xff00aa00,
    points: [[0, 25], [120, 45]] })) };
  await page.route('**/document.docx', r => r.fulfill({ body: bytes }));
  await page.route('**/ink.json', r => r.fulfill({ json: ink }));
  await page.goto('/pdf.html');
  await page.waitForFunction(() => window.pdfDimensions || window.pdfFailure);
  expect(await page.evaluate(() => window.pdfFailure)).toBeUndefined();
  const dims = await page.evaluate(() => window.pdfDimensions);
  expect(dims).toHaveLength(3);
  for (let i = 0; i < dims.length; i++) {
    await page.evaluate(i => window.wordPdf.page(i), i);
    await expect(page.locator('#word-print-root svg[data-document-ink] path')).toHaveCount(1);
    const output = info.outputPath(`page-${i + 1}.pdf`);
    await page.pdf({ path: output, width: `${dims[i].width / 96}in`,
      height: `${dims[i].height / 96}in`, printBackground: true,
      margin: { top: 0, bottom: 0, left: 0, right: 0 } });
    const text = execFileSync('pdftotext', [output, '-']).toString();
    expect(execFileSync('pdfinfo', [output]).toString()).toMatch(/Pages:\s+1\b/);
    expect(text).toContain(i === 0 ? 'Product' : i === 1 ? 'Second page' : 'Tiếng Việt');
    expect(text).toContain('Company header');
    expect(text).toContain('Confidential footer');
    if (i === 0) {
      expect(text).toContain('PDF-INSERTED');
      expect(text).not.toContain('PDF-DELETED');
      expect(text).toContain('LIST-ITEM-1');
      expect(text).toContain('LIST-ITEM-2');
    }
  }
});

for (const name of ['three', 'mixed', 'long', 'break']) {
  test(`offline complete snapshot: ${name}`, async ({ page }, info) => {
    test.setTimeout(180000);
    const root = process.env.WORD_PDF_FIXTURES;
    test.skip(!root || !existsSync(`${root}/${name}-render.docx`), 'Generate Dart acceptance fixtures first');
    const ink = JSON.parse(readFileSync(`${root}/${name}-ink.json`, 'utf8'));
    const external = [];
    await page.route('**/*', async route => {
      const url = new URL(route.request().url());
      if (url.hostname !== '127.0.0.1') { external.push(url.hostname); return route.abort(); }
      if (url.pathname.endsWith('/document.docx')) return route.fulfill({ body: readFileSync(`${root}/${name}-render.docx`) });
      if (url.pathname.endsWith('/ink.json')) return route.fulfill({ json: ink });
      return route.continue();
    });
    await page.goto('/pdf.html');
    await page.waitForFunction(() => window.pdfDimensions || window.pdfFailure);
    expect(await page.evaluate(() => window.pdfFailure)).toBeUndefined();
    const dims = await page.evaluate(() => window.pdfDimensions);
    if (name === 'long') expect(dims.length).toBeGreaterThanOrEqual(12);
    else expect(dims).toHaveLength(3);
    if (name === 'mixed') {
      expect(dims[0].width).toBeLessThan(dims[0].height);
      expect(dims[1].width).toBeGreaterThan(dims[1].height);
    }
    let fullText = '';
    let strokes = 0;
    for (let i = 0; i < dims.length; i++) {
      await page.evaluate(i => window.wordPdf.page(i), i);
      strokes += await page.locator('#word-print-root svg[data-document-ink] path').count();
      const output = info.outputPath(`page-${i + 1}.pdf`);
      await page.pdf({ path: output, width: `${dims[i].width / 96}in`, height: `${dims[i].height / 96}in`,
        printBackground: true, margin: { top: 0, bottom: 0, left: 0, right: 0 } });
      expect(execFileSync('pdfinfo', [output]).toString()).toMatch(/Pages:\s+1\b/);
      const text = execFileSync('pdftotext', [output, '-']).toString();
      expect(text).toContain('HEADER-ACCEPTANCE');
      fullText += text;
    }
    expect(strokes).toBe(ink.strokes.length);
    const count = name === 'long' ? 12 : 3;
    let previous = -1;
    for (let i = 1; i <= count; i++) {
      const marker = `PAGE-${String(i).padStart(2, '0')}`;
      expect(fullText.split(marker)).toHaveLength(2);
      expect(fullText.indexOf(marker)).toBeGreaterThan(previous);
      previous = fullText.indexOf(marker);
    }
    if (name === 'long') for (let i = 0; i < 95; i++) {
      expect(fullText.replace(/\s/g, '')).toContain(`ROW-6-${String(i).padStart(3, '0')}`);
    }
    expect(external).toEqual([]);
  });
}

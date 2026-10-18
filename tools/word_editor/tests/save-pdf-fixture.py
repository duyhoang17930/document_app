"""Synthetic single/multipage DOCX; no personal document content."""
import sys
from io import BytesIO
from zipfile import ZipFile, ZIP_DEFLATED
from lxml import etree as E

w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
w14 = 'http://schemas.microsoft.com/office/word/2010/wordml'
with ZipFile('tests/fixture.docx') as z:
    parts = {n: z.read(n) for n in z.namelist()}
root = E.fromstring(parts['word/document.xml'])
body = root.find('{'+w+'}body')
for p in list(body.findall('{'+w+'}p')):
    if p.find('.//{'+w+'}br') is not None or 'Second page' in ''.join(p.itertext()):
        body.remove(p)
section = body.find('{'+w+'}sectPr')
for page in range(1, int(sys.argv[1]) + 1):
    p = E.Element('{'+w+'}p')
    if page > 1:
        E.SubElement(E.SubElement(p, '{'+w+'}pPr'), '{'+w+'}pageBreakBefore')
    run = E.SubElement(p, '{'+w+'}r')
    E.SubElement(run, '{'+w+'}t').text = 'MARKER-PAGE-'+str(page)
    body.insert(list(body).index(section), p)
if int(sys.argv[1]) > 1:
    # Typical multipage report/TOC metadata which the exporter drops or
    # normalizes. This failed native preservation before the regression fix.
    for tc in root.iter('{'+w+'}tc'):
        props = tc.find('{'+w+'}tcPr')
        if props is None:
            props = E.Element('{'+w+'}tcPr'); tc.insert(0, props)
        margins = E.SubElement(props, '{'+w+'}tcMar')
        for side in ['top', 'left', 'bottom', 'right']:
            item = E.SubElement(margins, '{'+w+'}'+side)
            item.set('{'+w+'}w', '120'); item.set('{'+w+'}type', 'dxa')
    fields = E.fromstring(('<w:p xmlns:w="'+w+'">'
        '<w:r><w:lastRenderedPageBreak/></w:r>'
        '<w:r><w:rPr><w:webHidden/></w:rPr><w:fldChar w:fldCharType="begin"/></w:r>'
        '<w:r><w:rPr><w:webHidden/></w:rPr><w:instrText> PAGEREF target </w:instrText></w:r>'
        '<w:r><w:rPr><w:webHidden/></w:rPr><w:fldChar w:fldCharType="separate"/></w:r>'
        '<w:r><w:t>FIELD-RESULT</w:t></w:r>'
        '<w:r><w:rPr><w:webHidden/></w:rPr><w:fldChar w:fldCharType="end"/></w:r>'
        '<w:r><w:rPr><w:webHidden/></w:rPr></w:r></w:p>').encode())
    body.insert(list(body).index(section), fields)
for i, p in enumerate(root.iter('{'+w+'}p')):
    p.set('{'+w14+'}paraId', format(i + 1, '08X'))
parts['word/document.xml'] = E.tostring(root)
out = BytesIO()
with ZipFile(out, 'w', ZIP_DEFLATED) as z:
    for name, data in parts.items():
        z.writestr(name, data)
sys.stdout.buffer.write(out.getvalue())

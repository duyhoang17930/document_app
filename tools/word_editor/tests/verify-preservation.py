"""Independent checks against public fixture source, never a production merger."""
import json
import sys
from zipfile import ZipFile
from lxml import etree as E

source_path, saved_path, pages, passes = sys.argv[1:]
pages, passes = int(pages), int(passes)
w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
ns = {'w': w}
with ZipFile(source_path) as z:
    source = {n:z.read(n) for n in z.namelist()}
with ZipFile(saved_path) as z:
    saved = {n:z.read(n) for n in z.namelist()}
before, after = [E.fromstring(p['word/document.xml']) for p in [source,saved]]
def properties(root):
    return sorted((E.QName(child).localname, tuple(sorted(child.attrib.items())))
                  for child in root.find('.//w:sdtPr',ns))
assert properties(before) == properties(after)
for page in set([1, (pages+1)//2, pages]):
    marker = f'PAGE-{page:03d}'
    paragraphs = [p for p in after.findall('.//w:p',ns) if marker in ''.join(p.itertext())]
    assert len(paragraphs) == 1
    for n in range(1,passes+1):
        assert ''.join(paragraphs[0].itertext()).count(f'SEMANTIC-{n} tiếng Việt') == 1
assert len(after.findall('.//w:tbl',ns)) == pages
for name in source:
    if name.startswith(('word/media/', 'word/embeddings/', 'customXml/')):
        assert source[name] == saved[name], name
for name in ['word/document.xml','word/header1.xml','word/footer1.xml']:
    a,b = [E.fromstring(p[name]) for p in [source,saved]]
    assert [e.text for e in a.findall('.//w:instrText',ns)] == [e.text for e in b.findall('.//w:instrText',ns)]
assert ''.join(E.fromstring(saved['word/header1.xml']).itertext()) == ''.join(E.fromstring(source['word/header1.xml']).itertext())
assert ''.join(E.fromstring(saved['word/footer1.xml']).itertext()) == ''.join(E.fromstring(source['word/footer1.xml']).itertext())
assert len(after.findall('.//w:sectPr',ns)) == len(before.findall('.//w:sectPr',ns))
print(json.dumps({'valid': True,'editedParagraphs':len(set([1,(pages+1)//2,pages])),
                  'tables':pages,'controls':len(after.findall('.//w:sdt',ns)),
                  'headerFooterFields': True,'opaqueAndMediaBytes':True}))
